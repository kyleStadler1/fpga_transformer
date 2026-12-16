#!/usr/bin/env bash
set -euo pipefail

mode=${1:-demo}
if [[ $# -gt 1 || ( $mode != probe && $mode != demo && $mode != bench ) ]]; then
    echo 'Usage: bash demo.sh [probe|demo|bench]' >&2
    exit 2
fi

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
xrt_dir=${XILINX_XRT:-/opt/xilinx/xrt}
bdf=0000:83:00.1
model=${BITNET_MODEL:-build/model/model.bin}
build_dir=build/hft03-demo
image_sha=739aed98e68625b7d7804daadb620f938f94e4b3117437bfeec2853d90bd9a12
image_url=https://raw.githubusercontent.com/kyleStadler1/fpga_transformer/364532ad731bf445949e5a9c017978328342b9e8/artifacts/u55c/bitnet.xclbin
image=artifacts/u55c/bitnet.xclbin
if [[ ! -f $image ]]; then
    image=$build_dir/bitnet-$image_sha.xclbin
fi

check_sha256() {
    printf '%s  %s\n' "$1" "$2" | sha256sum -c
}

if [[ $mode != probe ]]; then
    check_sha256 757310a0169c55a4c42ab3ba96cb7a098cb6be8e4afc6df25d92c39057a6008e "$model"
fi

interface_file=/sys/bus/pci/devices/$bdf/interface_uuids
if [[ ! -r $interface_file ]] || ! grep -Fxiq b7ac1abe1e3e1cb686d5a81232452676 "$interface_file"; then
    echo "Expected U55C shell interface was not found on $bdf." >&2
    exit 1
fi

if ! command -v g++ >/dev/null; then
    echo 'The native XRT demo needs g++ on this host.' >&2
    exit 1
fi

mkdir -p -- "$build_dir"
export LD_LIBRARY_PATH="$xrt_dir/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
run_dir=$(mktemp -d "$build_dir/run.XXXXXX")
trap 'rm -f -- "$run_dir/demo" "$run_dir/bitnet.xclbin"; rmdir -- "$run_dir"' EXIT

if [[ ! -f $image ]]; then
    curl -fL "$image_url" -o "$run_dir/bitnet.xclbin"
    check_sha256 "$image_sha" "$run_dir/bitnet.xclbin"
    mv -- "$run_dir/bitnet.xclbin" "$image"
fi
check_sha256 "$image_sha" "$image"

g++ -std=c++17 -O2 -Wall -Wextra -isystem "$xrt_dir/include" -L "$xrt_dir/lib" \
    -x c++ - -o "$run_dir/demo" -lxrt_coreutil -pthread <<'CPP'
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
#include <iostream>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>

namespace {
using namespace std::chrono_literals;
using Clock = std::chrono::steady_clock;

constexpr int hbm_group = 39;
constexpr std::size_t model_bytes = 1076318208;
constexpr std::size_t arena_bytes = 1407668224;
constexpr std::size_t chunk_bytes = 8 * 1024 * 1024;

// Byte offsets relative to the user-managed compute unit.
constexpr uint32_t command = 0x800, status = 0x804, append = 0x808;
constexpr uint32_t output = 0x80c, limit = 0x810, append_position = 0x814;
constexpr uint32_t process_position = 0x818, count = 0x820, cycles = 0x824;
constexpr uint32_t reason = 0x828, ack = 0x82c, kv_prefix = 0x830;
constexpr uint32_t busy = 1, done = 2, output_valid = 8, fault_mask = 0xf4;

void require(bool condition, const char* message)
{
    if (!condition)
        throw std::runtime_error(message);
}

void probe(xrt::ip& ip)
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
              << " version=" << version << " clock_hz=" << clock_hz << " ABI=" << abi
              << " ticks=" << before << " -> " << after << std::endl;
    require(id == 0x424e5431 && version == 1 && clock_hz == 200000000 && abi == 2,
            "Unexpected BitNet register values");
    require(before != after && !(state & (busy | fault_mask | output_valid)),
            "Kernel clock stalled, or generation is busy, faulted, or has pending output");
    std::cout << "PROBE PASS" << std::endl;
}

void upload_and_verify(xrt::bo& buffer, std::ifstream& model)
{
    if (buffer.address() != 0) {
        std::cerr << "HBM buffer base: 0x" << std::hex << buffer.address() << std::dec << '\n';
        throw std::runtime_error("BitNet requires a buffer at device address zero");
    }

    const auto start = Clock::now();
    auto* mapped = buffer.map<char*>();
    require(static_cast<bool>(model.read(mapped, model_bytes)), "Could not read model.bin");
    std::memset(mapped + model_bytes, 0, arena_bytes - model_bytes);
    for (std::size_t offset = 0; offset < arena_bytes; offset += chunk_bytes) {
        const auto size = std::min(chunk_bytes, arena_bytes - offset);
        buffer.sync(XCL_BO_SYNC_BO_TO_DEVICE, size, offset);
    }

    // Erase each host-side chunk before reading HBM back to detect a no-op transfer.
    model.seekg(0);
    std::vector<char> expected(chunk_bytes);
    for (std::size_t offset = 0; offset < model_bytes; offset += chunk_bytes) {
        const auto size = std::min(chunk_bytes, model_bytes - offset);
        require(static_cast<bool>(model.read(expected.data(), size)), "Could not reread model.bin");
        for (std::size_t i = 0; i < size; ++i)
            mapped[offset + i] = static_cast<char>(~static_cast<unsigned char>(expected[i]));
        buffer.sync(XCL_BO_SYNC_BO_FROM_DEVICE, size, offset);
        if (std::memcmp(mapped + offset, expected.data(), size) != 0) {
            std::cerr << "HBM readback mismatch in chunk at byte " << offset << '\n';
            throw std::runtime_error("Model upload verification failed");
        }
    }
    std::cout << "HBM upload and model readback PASS ("
              << std::chrono::duration<double>(Clock::now() - start).count() << " s)" << std::endl;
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

void report_hidden(xrt::bo& buffer, const char* label, std::size_t hbm_offset)
{
    constexpr std::size_t hidden_bytes = 2560 * sizeof(uint16_t);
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

double generate(xrt::ip& ip, xrt::bo& buffer, const char* label,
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

void benchmark(xrt::ip& ip, xrt::bo& buffer)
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
            generate(ip, buffer, "Benchmark prefill", prompt, {9906});
            const auto elapsed = generate(ip, buffer, "Benchmark decode", {}, continuation);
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
        require(argc == 5, "Expected BDF, xclbin, mode and model path");
        const std::string mode = argv[3];
        const auto probe_only = mode == "probe";
        const auto binary = xrt::xclbin(std::string(argv[2]));
        std::ifstream model;
        if (!probe_only) {
            model.open(argv[4], std::ios::binary | std::ios::ate);
            require(model && model.tellg() == static_cast<std::streamoff>(model_bytes),
                    "Expected the verified 1,076,318,208-byte model.bin");
            model.seekg(0);
            bool group_found = false;
            for (const auto& bank : binary.get_mems()) {
                if (bank.get_index() == hbm_group && bank.get_tag() == "MBG[0:3]" && bank.get_used() &&
                    bank.get_base_address() == 0 && bank.get_size_kb() * 1024 >= arena_bytes)
                    group_found = true;
            }
            require(group_found, "XRT metadata lacks the expected shared HBM group 39");
        }

        auto device = xrt::device(std::string(argv[1]));
        std::cout << "Loading BitNet user image on " << argv[1] << std::endl;
        const auto uuid = device.load_xclbin(binary);
        auto ip = xrt::ip(device, uuid, "bitnet_xrt:{bitnet_xrt_1}");
        probe(ip);
        if (probe_only)
            return 0;

        std::cout << "Uploading model to shared HBM group " << hbm_group << std::endl;
        auto buffer = xrt::bo(device, arena_bytes, xrt::bo::flags::normal, hbm_group);
        upload_and_verify(buffer, model);
        clear_context(ip);
        generate(ip, buffer, "BOS smoke", {128000}, {11});
        clear_context(ip);
        generate(ip, buffer, "Hello demo", {128000, 9906}, {11, 358});
        if (mode == "bench")
            benchmark(ip, buffer);
        clear_context(ip);
        return 0;
    } catch (const std::exception& error) {
        std::cerr << "FAIL: " << error.what() << '\n';
        return 1;
    }
}
CPP

"$run_dir/demo" "$bdf" "$image" "$mode" "$model"
