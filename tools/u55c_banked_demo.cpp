#include <xrt/experimental/xrt_ip.h>
#include <xrt/experimental/xrt_xclbin.h>
#include <xrt/xrt_bo.h>
#include <xrt/xrt_device.h>

#include <algorithm>
#include <chrono>
#include <cstdint>
#include <cstring>
#include <exception>
#include <fstream>
#include <filesystem>
#include <iostream>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>

namespace {
using namespace std::chrono_literals;
using Clock = std::chrono::steady_clock;

constexpr std::size_t bank_bytes = 512ULL * 1024 * 1024;
constexpr std::size_t channel_bytes = 68079616;
constexpr unsigned shared_banks = 3;
constexpr unsigned lanes = 16;
constexpr std::size_t model_bytes = 1076318208;
constexpr std::size_t arena_bytes = 1407668224;
constexpr std::size_t chunk_bytes = 8 * 1024 * 1024;

// Byte offsets relative to the user-managed compute unit.
constexpr uint32_t command = 0x800, status = 0x804, append = 0x808;
constexpr uint32_t output = 0x80c, limit = 0x810, append_position = 0x814;
constexpr uint32_t process_position = 0x818, count = 0x820, cycles = 0x824;
constexpr uint32_t reason = 0x828, ack = 0x82c, kv_prefix = 0x830;
constexpr uint32_t busy = 1, done = 2, output_valid = 8, fault_mask = 0xf4;

void require(bool condition, const std::string& message)
{
    if (!condition)
        throw std::runtime_error(message);
}

unsigned image_clock_mhz(const xrt::xclbin& binary)
{
    const auto* topology = binary.get_axlf_section<const clock_freq_topology*>(CLOCK_FREQ_TOPOLOGY);
    for (int i = 0; i < topology->m_count; ++i) {
        const auto& clock = topology->m_clock_freq[i];
        if (clock.m_type == CT_DATA && clock.m_freq_Mhz > 0)
            return clock.m_freq_Mhz;
    }
    throw std::runtime_error("Missing DATA clock in the xclbin");
}

void probe(xrt::ip& ip, unsigned clock_mhz)
{
    const auto id = ip.read_register(0x000);
    const auto version = ip.read_register(0x004);
    const auto clock_hz = ip.read_register(0x00c);
    const auto abi = ip.read_register(0x024);
    const auto before = ip.read_register(0x020);
    std::this_thread::sleep_for(1ms);
    const auto after = ip.read_register(0x020);
    const auto state = ip.read_register(status);

    std::cout << "ID=0x" << std::hex << id << " status=0x" << state << std::dec
              << " version=" << version << " nominal_clock_hz=" << clock_hz
              << " image_clock_MHz=" << clock_mhz << " ABI=" << abi
              << " ticks=" << before << " -> " << after << std::endl;
    require(id == 0x424e5431 && version == 1 && clock_hz == 200000000 && abi == 2,
            "Unexpected BitNet register values");
    require(ip.read_register(0x90c) == lanes + 2, "Expected 18 monitored AXI ports");
    require(before != after && !(state & (busy | fault_mask | output_valid)),
            "Kernel clock stalled, or generation is busy, faulted, or has pending output");
    std::cout << "PROBE PASS" << std::endl;
}

// Each allocation uses the individual bank from this xclbin's XRT topology.
int bank_group(const xrt::xclbin& binary, unsigned bank)
{
    const auto tag = "HBM[" + std::to_string(bank) + "]";
    for (const auto& mem : binary.get_mems()) {
        if (mem.get_tag() == tag && mem.get_used() &&
            mem.get_base_address() == bank * bank_bytes && mem.get_size_kb() * 1024ULL == bank_bytes)
            return mem.get_index();
    }
    throw std::runtime_error("Missing physical bank " + tag);
}

void upload_bank(xrt::bo& bo, unsigned bank, std::size_t bytes, std::ifstream& file, std::size_t file_bytes)
{
    require(bo.address() == bank * bank_bytes, "HBM allocation outside expected absolute address");
    auto* mapped = bo.map<char*>();
    const auto start = file.tellg();
    require(static_cast<bool>(file.read(mapped, file_bytes)), "Short model/channel file");
    std::memset(mapped + file_bytes, 0, bytes - file_bytes);
    std::vector<char> expected(chunk_bytes);
    file.seekg(start);
    for (std::size_t off = 0; off < bytes; off += chunk_bytes) {
        const auto n = std::min(chunk_bytes, bytes - off);
        const auto nfile = off < file_bytes ? std::min(n, file_bytes - off) : 0;
        if (nfile)
            require(static_cast<bool>(file.read(expected.data(), nfile)), "Short read during verification");
        std::fill(expected.begin() + nfile, expected.begin() + n, 0);
        bo.sync(XCL_BO_SYNC_BO_TO_DEVICE, n, off);
        bo.sync(XCL_BO_SYNC_BO_FROM_DEVICE, n, off);
        require(std::memcmp(mapped + off, expected.data(), n) == 0,
                "HBM readback failed in bank " + std::to_string(bank) + " at byte " + std::to_string(off));
    }
}

std::vector<xrt::bo> load_model(xrt::device& device, const xrt::xclbin& binary,
                                 std::ifstream& model, const std::filesystem::path& channel_dir)
{
    std::vector<xrt::bo> buffers;
    buffers.reserve(shared_banks + lanes);
    for (unsigned bank = 0; bank < shared_banks + lanes; ++bank) {
        const auto base = bank * bank_bytes;
        const auto bytes = bank < shared_banks ? std::min(bank_bytes, arena_bytes - base) : channel_bytes;
        buffers.emplace_back(device, bytes, xrt::bo::flags::normal, bank_group(binary, bank));
        if (bank < shared_banks) {
            upload_bank(buffers.back(), bank, bytes, model, base < model_bytes ? std::min(bytes, model_bytes - base) : 0);
        } else {
            const auto lane = bank - shared_banks;
            const auto path = channel_dir / (std::string(lane < 10 ? "channel0" : "channel") + std::to_string(lane) + ".bin");
            require(std::filesystem::file_size(path) == channel_bytes, "Incorrect size for " + path.string());
            std::ifstream channel(path, std::ios::binary);
            upload_bank(buffers.back(), bank, bytes, channel, bytes);
        }
    }
    std::cout << "Verified shared HBM banks 0-2 and weight banks 3-18" << std::endl;
    return buffers;
}

struct Completion {
    uint32_t state = 0;
    std::vector<uint32_t> tokens;
};

Completion wait_for_completion(xrt::ip& ip, std::size_t expected_count)
{
    Completion result;
    const auto deadline = Clock::now() + 30s;
    bool exceeded_deadline = false;
    std::size_t seen = 0;
    for (;;) {
        result.state = ip.read_register(status);
        if (result.state & output_valid) {
            const auto token = ip.read_register(output);
            if (++seen <= expected_count) {
                result.tokens.push_back(token);
                std::cout << "FPGA token: " << token << std::endl;
            }
        } else if (!(result.state & busy) && (result.state & (done | fault_mask))) {
            require(seen <= expected_count, "FPGA emitted more output than requested");
            require(!exceeded_deadline, "Generation completed after the 30 s deadline");
            return result;
        } else {
            require(!exceeded_deadline || (result.state & busy),
                    "FPGA became idle without reporting completion");
            std::this_thread::sleep_for(1ms);
        }

        if (!exceeded_deadline && Clock::now() >= deadline) {
            require(result.state & busy, "No generation completion after 30 s");
            exceeded_deadline = true;
            std::cerr << "FPGA still busy after 30 s. Keeping HBM allocated until idle. "
                         "Leave the process running and notify the lab operator.\n";
        }
    }
}

void clear_context(xrt::ip& ip)
{
    require(!(ip.read_register(status) & (busy | output_valid)), "Context is in use");
    ip.write_register(ack, 1);
    ip.write_register(command, 3);
    const auto result = wait_for_completion(ip, 0);
    if (result.state != done) {
        std::cerr << "Clear status=0x" << std::hex << result.state << std::dec
                  << " reason=" << ip.read_register(reason) << '\n';
        throw std::runtime_error("Context clear failed");
    }
    require(ip.read_register(append_position) == 0 && ip.read_register(process_position) == 0 &&
            ip.read_register(kv_prefix) == 0 && ip.read_register(count) == 0,
            "Context positions did not clear");
    ip.write_register(ack, 1);
}

void report_hidden(xrt::bo& buffer, const char* label, std::size_t absolute_offset)
{
    constexpr std::size_t hidden_bytes = 2560 * sizeof(uint16_t);
    const auto hbm_offset = absolute_offset - buffer.address();
    require(hbm_offset + hidden_bytes <= buffer.size(), "Diagnostic block outside scratch bank");
    const auto* mapped = buffer.map<unsigned char*>() + hbm_offset;
    buffer.sync(XCL_BO_SYNC_BO_FROM_DEVICE, hidden_bytes, hbm_offset);

    uint64_t fingerprint = 14695981039346656037ULL; // FNV-1a over the raw bytes.
    std::size_t nonzero = 0;
    for (std::size_t i = 0; i < hidden_bytes; i += 2) {
        nonzero += (mapped[i] != 0 || (mapped[i + 1] & 0x7f) != 0);
        fingerprint = (fingerprint ^ mapped[i]) * 1099511628211ULL;
        fingerprint = (fingerprint ^ mapped[i + 1]) * 1099511628211ULL;
    }

    std::cout << label << " nonzero=" << nonzero << " fnv1a64=0x" << std::hex << fingerprint
              << " first_bf16=";
    for (std::size_t i = 0; i < 16; i += 2)
        std::cout << ' ' << (mapped[i] | (static_cast<unsigned>(mapped[i + 1]) << 8));
    std::cout << std::dec << std::endl;
}

void report_inference_mismatch(xrt::ip& ip, xrt::bo& buffer)
{
    const auto decoder_progress = ip.read_register(0x0614);
    std::cout << "decoder layers=" << ((decoder_progress >> 8) & 0x3f)
              << " stage=" << (decoder_progress & 0x3f) << " cycles=" << ip.read_register(0x0610)
              << " child_errors=0x" << std::hex << ip.read_register(0x061c) << std::dec << std::endl;
    std::cout << "head token=" << ip.read_register(0x0724)
              << " logit=0x" << std::hex << ip.read_register(0x0728) << std::dec
              << " rows=" << ip.read_register(0x0734) << " cycles=" << ip.read_register(0x0720)
              << " read_beats=" << ip.read_register(0x072c) << std::endl;

    // Decoder ping, pong and result at SCRATCH_OFFSET + 0x40000/0x42000/0x44000.
    constexpr std::size_t scratch_offset = 0x52e75000;
    report_hidden(buffer, "decoder ping", scratch_offset + 0x40000);
    report_hidden(buffer, "decoder pong", scratch_offset + 0x42000);
    report_hidden(buffer, "final norm", scratch_offset + 0x44000);
}

double generate(xrt::ip& ip, xrt::bo& buffer, unsigned clock_mhz, const char* label,
                const std::vector<uint32_t>& prompt, const std::vector<uint32_t>& expected)
{
    const auto before = ip.read_register(append_position);
    std::cout << label << (prompt.empty() ? " | continuing retained context" : " | prompt IDs:");
    for (const auto token : prompt)
        std::cout << ' ' << token;
    std::cout << std::endl;

    for (const auto token : prompt)
        ip.write_register(append, token);
    const auto prompt_end = before + prompt.size();
    require(ip.read_register(append_position) == prompt_end, "Prompt append failed");
    ip.write_register(limit, static_cast<uint32_t>(expected.size()));
    const auto start = Clock::now();
    ip.write_register(command, 1);

    const auto result = wait_for_completion(ip, expected.size());
    const auto stop = ip.read_register(reason);
    const auto generated = ip.read_register(count);
    const auto appended = ip.read_register(append_position);
    const auto processed = ip.read_register(process_position);
    const auto prefix = ip.read_register(kv_prefix);
    const auto cycle_count = ip.read_register(cycles);
    const auto seconds = std::chrono::duration<double>(Clock::now() - start).count();
    std::cout << "status=0x" << std::hex << result.state << std::dec << " stop=" << stop
              << " count=" << generated << " cycles=" << cycle_count
              << " append=" << appended << " process=" << processed << " KV=" << prefix
              << " fpga_seconds=" << cycle_count / (clock_mhz * 1.0e6)
              << " cycles_per_generated_token=" << static_cast<double>(cycle_count) / expected.size()
              << " host_seconds=" << seconds << std::endl;
    ip.write_register(ack, 1);
    require(result.state == (0x100 | done) && stop == 2 && generated == expected.size() &&
            appended == prompt_end + expected.size() && processed == appended - 1 && prefix == processed,
            "Unexpected generation completion");
    if (result.tokens != expected) {
        report_inference_mismatch(ip, buffer);
        clear_context(ip);
        throw std::runtime_error("FPGA tokens differ from the reference");
    }
    std::cout << label << " PASS" << std::endl;
    return seconds;
}

void benchmark(xrt::ip& ip, xrt::bo& buffer, unsigned clock_mhz)
{
    // Use the same prompts, expected outputs, and sample count as the Kria RC7 profile.
    const std::vector<uint32_t> continuation{0, 2650, 649, 358, 7945, 499, 3432, 30};
    for (const auto context : {8, 32}) {
        std::vector<uint32_t> prompt{1502, 25};
        prompt.insert(prompt.end(), context - 8, 13);
        prompt.insert(prompt.end(), {22691, 0, 128009, 72803, 25, 220});
        double total_rate = 0;
        for (int repeat = 0; repeat < 2; ++repeat) {
            clear_context(ip);
            generate(ip, buffer, clock_mhz, "Benchmark prefill", prompt, {9906});
            const auto elapsed = generate(ip, buffer, clock_mhz, "Benchmark decode", {}, continuation);
            total_rate += continuation.size() / elapsed;
        }
        std::cout << "Context " << context << " | mean decode tokens/s: " << total_rate / 2
                  << std::endl;
    }
}
} // namespace

int main(int argc, char** argv)
{
    try {
        require(argc == 6, "Expected BDF, xclbin, mode, model path and channel directory");
        const std::string mode = argv[3];
        const auto probe_only = mode == "probe";
        const auto binary = xrt::xclbin(std::string(argv[2]));
        std::ifstream model;
        if (!probe_only) {
            model.open(argv[4], std::ios::binary | std::ios::ate);
            require(model && model.tellg() == static_cast<std::streamoff>(model_bytes),
                    "Expected the verified 1,076,318,208-byte model.bin");
            model.seekg(0);

        }

        auto device = xrt::device(std::string(argv[1]));
        std::cout << "Loading BitNet user image on " << argv[1] << std::endl;
        const auto uuid = device.load_xclbin(binary);
        auto ip = xrt::ip(device, uuid, "bitnet_u55c:{bitnet_u55c_1}");
        const auto clock_mhz = image_clock_mhz(binary);
        probe(ip, clock_mhz);
        if (probe_only)
            return 0;

        const auto start = Clock::now();
        auto banks = load_model(device, binary, model, argv[5]);
        auto& buffer = banks[shared_banks - 1];  // scratch diagnostics live in HBM[2]
        std::cout << "Upload and readback seconds: "
                  << std::chrono::duration<double>(Clock::now() - start).count() << std::endl;
        clear_context(ip);
        generate(ip, buffer, clock_mhz, "BOS smoke", {128000}, {11});
        clear_context(ip);
        generate(ip, buffer, clock_mhz, "Hello demo", {128000, 9906}, {11, 358});
        if (mode == "bench")
            benchmark(ip, buffer, clock_mhz);
        clear_context(ip);
        return 0;
    } catch (const std::exception& error) {
        std::cerr << "FAIL: " << error.what() << '\n';
        return 1;
    }
}
