#pragma once

#include "../features.hpp"
#include <chrono>
#include <filesystem>

namespace gloss::gameplay {
    // Owned by the Items page and accessed only while the overlay lock is held.
    class ItemSupport {
    public:
        explicit ItemSupport(std::filesystem::path directory);
        void Poll();
        features::Result Add(int list, int itemId, int count);
        bool Ready() const { return ready && !pending; }
        bool Pending() const { return pending; }
        const std::string &Message() const { return message; }

    private:
        std::filesystem::path directory;
        std::string token, submittedToken, message;
        bool ready{}, pending{};
        std::chrono::steady_clock::time_point nextPoll{}, submittedAt{};
    };
}
