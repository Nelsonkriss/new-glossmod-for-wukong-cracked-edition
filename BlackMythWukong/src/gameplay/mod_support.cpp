#include "mod_support.hpp"
#include "../runtime.hpp"
#include <ctime>
#include <fstream>
#include <sstream>
#include <stdexcept>

namespace gloss::gameplay {
    using Clock = std::chrono::steady_clock;
    using namespace std::chrono_literals;

    ModSupport &ModSupport::For(std::string_view channel) {
        static ModSupport travel("travel"), forms("forms");
        if (channel == "travel") return travel;
        if (channel == "forms") return forms;
        throw std::invalid_argument("Unknown GlossTrainer mod channel");
    }

    ModSupport::ModSupport(std::string_view channel) {
        const auto dir = DataDirectory().parent_path().parent_path() / "ue4ss/Mods/GlossItemSupport";
        const std::string stem(channel);
        statePath = dir / (stem + "-state.txt");
        requestPath = dir / (stem + "-request.txt");
        tempPath = dir / (stem + "-request.tmp");
    }

    void ModSupport::Poll() {
        const auto now = Clock::now();
        if (now < nextPoll) return;
        nextPoll = now + 200ms;
        std::ifstream input(statePath, std::ios::binary);
        std::string header, row, detail, snapshot, trailer;
        std::string current, status, ack, extra;
        long long stamp{};
        const auto wall = std::time(nullptr);
        const bool complete = std::getline(input, header) && std::getline(input, detail) &&
            std::getline(input, snapshot) && std::getline(input, trailer);
        std::istringstream fields(header);
        // The repeated token distinguishes a complete publication from a partial write.
        const bool valid = complete && (fields >> current >> stamp >> status >> ack) && !(fields >> extra) &&
            current.size() <= 128 && trailer == current && stamp >= wall - 4 && stamp <= wall &&
            snapshot.size() <= 32768 && detail.size() <= 1024;
        ready = valid && status == "ready";
        token = ready ? current : std::string{};
        data = valid ? snapshot : std::string{};
        if (Pending()) {
            if (valid && ack == submitted) submitted.clear();
            else if (now - submittedAt > 6s) {
                submitted.clear();
                message = "Request timed out. Check the game before retrying.";
                return;
            } else {
                message = "Waiting for the game to handle the request.";
                return;
            }
        }
        message = valid ? detail : "Waiting for the UE4SS gameplay module.";
    }

    features::Result ModSupport::Submit(std::string command) {
        Poll();
        if (!Ready() || command.empty() || command.size() > 2048 ||
            command.find_first_of("\r\n") != std::string::npos)
            return {false, "Gameplay control unavailable."};
        std::ofstream out(tempPath, std::ios::trunc | std::ios::binary);
        out << token << ' ' << std::time(nullptr) << ' ' << command << '\n';
        out.close();
        if (!out) return {false, "Could not write the request."};
        std::error_code ec;
        std::filesystem::rename(tempPath, requestPath, ec);
        if (ec) return {false, "Could not send the request."};
        submitted = token;
        submittedAt = Clock::now();
        message = "Waiting for the game to handle the request.";
        return {true, message};
    }
}
