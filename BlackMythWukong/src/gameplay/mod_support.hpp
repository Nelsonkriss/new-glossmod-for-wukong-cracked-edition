#pragma once
#include "../features.hpp"
#include <chrono>
#include <filesystem>
#include <string>
#include <string_view>

namespace gloss::gameplay {
    class ModSupport {
    public:
        static ModSupport &For(std::string_view channel);
        void Poll();
        bool Ready() const { return ready && !Pending(); }
        bool Pending() const { return !submitted.empty(); }
        const std::string &Message() const { return message; }
        const std::string &Data() const { return data; }
        features::Result Submit(std::string command);

    private:
        explicit ModSupport(std::string_view channel);
        std::filesystem::path statePath, requestPath, tempPath;
        std::string token, submitted, message, data;
        bool ready{};
        std::chrono::steady_clock::time_point nextPoll{}, submittedAt{};
    };
}
