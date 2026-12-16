#!/usr/bin/env bash
set -euo pipefail

mode=${1:-demo}
if [[ $# -gt 1 || ( $mode != probe && $mode != demo ) ]]; then
    echo 'Usage: bash demo.sh [probe|demo]' >&2
    exit 2
fi

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
xrt_dir=${XILINX_XRT:-/opt/xilinx/xrt}
bdf=0000:83:00.1
model=${BITNET_MODEL:-build/model/model.bin}
build_dir=build/hft03-demo
image=$build_dir/bitnet.xclbin
image_sha=a52ef3ccb94a89d73b4a7000322f9e21c112231117739eb6d7a957398bb82a61
image_url=https://raw.githubusercontent.com/pratyaygopal/bitnet-u55c/b876073098767df3c9617dd396f2add4a6788ad4/artifacts/u55c/bitnet.xclbin

check_sha256() {
    printf '%s  %s\n' "$1" "$2" | sha256sum -c
}

if [[ $mode == demo ]]; then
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

void generate(xrt::ip& ip, const char* label, const std::vector<uint32_t>& prompt,
              const std::vector<uint32_t>& expected)
{
    std::cout << label << " | prompt IDs:";
    for (const auto token : prompt)
        std::cout << ' ' << token;
    std::cout << std::endl;

    clear_context(ip);
    for (const auto token : prompt)
        ip.write_register(append, token);
    require(ip.read_register(append_position) == prompt.size(), "Prompt append failed");
    ip.write_register(limit, static_cast<uint32_t>(expected.size()));
    ip.write_register(command, 1);

    const auto result = wait_for_completion(ip, expected.size());
    const auto stop = ip.read_register(reason);
    const auto generated = ip.read_register(count);
    const auto appended = ip.read_register(append_position);
    const auto processed = ip.read_register(process_position);
    const auto prefix = ip.read_register(kv_prefix);
    std::cout << "status=0x" << std::hex << result.state << std::dec << " stop=" << stop
              << " count=" << generated << " cycles=" << ip.read_register(cycles)
              << " append=" << appended << " process=" << processed << " KV=" << prefix << std::endl;
    ip.write_register(ack, 1);
    require(result.state == (0x100 | done) && stop == 2 && generated == expected.size() &&
            appended == prompt.size() + expected.size() && processed == appended - 1 && prefix == processed,
            "Unexpected generation completion");
    require(result.tokens == expected, "FPGA tokens differ from the reference");
    std::cout << label << " PASS" << std::endl;
}
} // namespace

int main(int argc, char** argv)
{
    try {
        require(argc == 5, "Expected BDF, xclbin, mode and model path");
        const auto probe_only = std::string(argv[3]) == "probe";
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
        generate(ip, "BOS smoke", {128000}, {11});
        generate(ip, "Hello demo", {128000, 9906}, {11, 358});
        clear_context(ip);
        return 0;
    } catch (const std::exception& error) {
        std::cerr << "FAIL: " << error.what() << '\n';
        return 1;
    }
}
CPP

"$run_dir/demo" "$bdf" "$image" "$mode" "$model"
