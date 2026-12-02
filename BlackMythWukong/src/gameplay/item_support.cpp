#include "item_support.hpp"
#include <array>
#include <ctime>
#include <fstream>
#include <sstream>
#include <utility>

namespace gloss::gameplay {
    using namespace std::chrono_literals;
    using Clock = std::chrono::steady_clock;

    ItemSupport::ItemSupport(std::filesystem::path directory)
        : directory(std::move(directory)) {}

    void ItemSupport::Poll() {
        const auto now = Clock::now();
        if (now < nextPoll) return;
        nextPoll = now + 250ms;

        std::array<char, 256> line{};
        std::ifstream state(directory / "state.txt");
        std::string current, status, extra;
        long long stamp{};
        bool valid = false;
        if (state.getline(line.data(), line.size()) && !state.eof()) {
            std::istringstream fields(line.data());
            const auto wall = std::time(nullptr);
            valid = (fields >> current >> stamp >> status) && !(fields >> extra) &&
                current.size() <= 128 &&
                current.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-") == std::string::npos &&
                stamp >= wall - 4 && stamp <= wall;
        }
        ready = valid && (status == "ready" || status == "dispatched" || status == "failed");
        token = ready ? current : std::string{};
        if (pending) {
            if (ready && token != submittedToken) {
                pending = false;
            } else if (now - submittedAt > 6s) {
                pending = false;
                message = "未收到物品指令回复，请先查看背包再添加。";
                return;
            } else {
                return;
            }
        }
        if (!submittedToken.empty() && submittedToken == token) {
            message = "未收到物品指令回复，请先查看背包再添加。";
        } else if (valid && status == "unavailable") {
            message = "当前版本的游戏物品指令不可用。";
        } else if (!ready) {
            message = valid && status == "waiting" ? "请先载入可操作的角色。" :
                "等待 UE4SS 加载 GlossTrainer 物品模块。";
        } else if (status == "failed") {
            message = "物品指令执行失败，请查看背包。";
        } else if (status == "dispatched") {
            message = "物品指令已发送，请查看背包。";
        } else {
            message = "GlossTrainer 物品模块已连接。";
        }
    }

    features::Result ItemSupport::Add(int list, int itemId, int count) {
        if (!Ready() || list == 16 || itemId <= 0 || count < 1 || count > 999999)
            return {false, "此物品或数量不可用。"};
        const auto tmp = directory / "request.tmp";
        std::ofstream out(tmp, std::ios::binary | std::ios::trunc);
        out << token << ' ' << std::time(nullptr) << ' ' << (list == 15 ? "spell" : "item")
            << ' ' << itemId << ' ' << count << '\n';
        out.close();
        if (!out) return {false, "无法写入物品请求。"};
        std::error_code error;
        std::filesystem::rename(tmp, directory / "request.txt", error);
        if (error) return {false, "无法提交物品请求。"};
        submittedToken = token;
        submittedAt = Clock::now();
        pending = true;
        message = "正在等待物品指令结果。";
        return {true, message};
    }
}
