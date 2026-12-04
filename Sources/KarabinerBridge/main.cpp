#include <atomic>
#include <array>
#include <cstring>
#include <fcntl.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <chrono>
#include <cstdint>
#include <iostream>
#include <memory>
#include <string_view>
#include <thread>
#include <unistd.h>

#include <pqrs/karabiner/driverkit/virtual_hid_device_service.hpp>
#include <pqrs/osx/autorelease_pool.hpp>

static int connectSocket(std::string_view path, bool nonblocking = false) {
    sockaddr_un address{};
    address.sun_family = AF_UNIX;
    if (path.size() >= sizeof(address.sun_path)) return -1;
    std::memcpy(address.sun_path, path.data(), path.size());

    const int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0) return -1;
    if ((nonblocking && fcntl(fd, F_SETFL, O_NONBLOCK) < 0) ||
        connect(fd, reinterpret_cast<sockaddr*>(&address), sizeof(address)) < 0) {
        close(fd);
        return -1;
    }
    return fd;
}

int main(int argc, char* argv[]) {
    const bool vertical = argc == 2 && std::string_view(argv[1]) == "--vertical";
    const bool stream = argc == 2 && std::string_view(argv[1]) == "--stream";
    const bool socketMode = argc == 3 && std::string_view(argv[1]) == "--socket";
    const bool checkService = argc == 2 && std::string_view(argv[1]) == "--check-service";
    if (argc > 1 && !vertical && !stream && !socketMode && !checkService) {
        std::cerr << "Usage: direwolf-hid-bridge [--vertical | --stream | --socket path | --check-service]\n";
        return 2;
    }
    if (geteuid() != 0) {
        std::cerr << "Run this test with sudo; the Karabiner socket is root-only.\n";
        return 2;
    }

    using namespace std::chrono_literals;
    namespace driverkit = pqrs::karabiner::driverkit;
    if (checkService) {
        const auto path = driverkit::virtual_hid_device_service::constants::get_server_socket_file_path();
        const int service = connectSocket(path.native(), true);
        if (service < 0) return 1;
        close(service);
        return 0;
    }
    pqrs::dispatcher::extra::initialize_shared_dispatcher(
        pqrs::osx::autorelease_pool::execute_with_autorelease_pool);

    std::atomic<bool> ready = false;
    auto client = std::make_unique<driverkit::virtual_hid_device_service::client>();
    client->connected.connect([&] { client->async_virtual_hid_pointing_initialize(); });
    client->virtual_hid_pointing_ready.connect([&](bool value) { ready = value; });
    client->async_start();

    const auto deadline = std::chrono::steady_clock::now() + 5s;
    while (!ready && std::chrono::steady_clock::now() < deadline) {
        std::this_thread::sleep_for(25ms);
    }

    if (stream || socketMode) {
        int input = STDIN_FILENO;
        if (ready && socketMode) {
            input = connectSocket(argv[2]);
            ready = input >= 0;
        }
        if (!ready) {
            std::cerr << "Virtual mouse is not ready. Check the Karabiner driver and daemon.\n";
        } else {
            std::cerr << "Virtual HID mouse ready.\n";
        }
        std::array<unsigned char, 3> data{};
        size_t buffered = 0;
        bool pressed = false;
        bool valid = ready;
        while (ready) {
            const auto n = read(input, data.data() + buffered, data.size() - buffered);
            if (n == 0) break;
            if (n < 0) {
                if (errno == EINTR) continue;
                valid = false;
                break;
            }
            buffered += static_cast<size_t>(n);
            if (buffered != data.size()) continue;
            buffered = 0;
            const auto x = static_cast<int8_t>(data[0]);
            const auto y = static_cast<int8_t>(data[1]);
            if (x == -128 || y == -128 || (data[2] != 0 && data[2] != 1)) {
                valid = false;
                break;
            }
            driverkit::virtual_hid_device_driver::hid_report::pointing_input report{};
            report.x = static_cast<uint8_t>(x);
            report.y = static_cast<uint8_t>(y);
            pressed = data[2] == 1;
            if (pressed) report.buttons.insert(1);
            client->async_post_report(report);
        }
        if (socketMode && input >= 0 && input != STDIN_FILENO) close(input);
        if (ready && pressed) {
            client->async_post_report(driverkit::virtual_hid_device_driver::hid_report::pointing_input{});
        }
        if (ready) std::this_thread::sleep_for(100ms);
        client.reset();
        pqrs::dispatcher::extra::terminate_shared_dispatcher();
        return valid && ready && buffered == 0 ? 0 : 1;
    }

    const int reportsPerSweep = vertical ? 480 : 120;
    const int step = vertical ? 6 : 3;
    int count = 0;
    if (ready) {
        std::cout << "Virtual mouse ready. Focus the game now; movement starts in 4 seconds.\n" << std::flush;
        std::this_thread::sleep_for(4s);
        // Repeat in the same game focus to distinguish activation from idle restarts.
        for (int pass = 0; pass < 3 && ready; ++pass) {
            const int direction = pass % 2 == 0 ? 1 : -1;
            const char* label = vertical ? (direction == 1 ? ": up" : ": down")
                                         : (direction == 1 ? ": right" : ": left");
            std::cout << "Sweep " << pass + 1 << label << std::endl;
            for (int i = 0; i < reportsPerSweep && ready; ++i) {
                driverkit::virtual_hid_device_driver::hid_report::pointing_input report{};
                report.x = static_cast<uint8_t>(vertical ? 0 : direction * step);
                report.y = static_cast<uint8_t>(vertical ? -direction * step : 0);
                client->async_post_report(report);
                ++count;
                std::this_thread::sleep_for(8ms);
            }
            if (!vertical && pass < 2) std::this_thread::sleep_for(2s);
        }
    }

    client.reset();
    pqrs::dispatcher::extra::terminate_shared_dispatcher();
    if (count != 3 * reportsPerSweep) {
        std::cerr << "Virtual mouse did not complete the test. Check the driver and daemon. Reports queued: "
                  << count << '\n';
        return 1;
    }
    std::cout << "Relative HID reports queued: " << count << '\n';
}
