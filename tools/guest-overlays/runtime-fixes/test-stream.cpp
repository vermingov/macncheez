#include <indium/indium.hpp>
#include <atomic>
#include <chrono>
#include <cstdio>
#include <cstring>
#include <cstdlib>
#include <thread>
#include <vector>

int main() {
    using namespace Indium;
    const bool validate = std::getenv("INDIUM_TEST_VALIDATION") != nullptr;
    Indium::init(nullptr, 0, validate);
    int failures = 0;
    {
        auto device = Indium::createSystemDefaultDevice();
        if (!device) return 2;
        std::atomic<bool> polling{true};
        std::thread worker([&]{
            while (polling.load()) device->pollEvents(UINT64_MAX);
        });
        auto queue = device->newCommandQueue();
        constexpr size_t width = 64, count = 64, stride = width * width * 4;
        auto desc = TextureDescriptor::texture2DDescriptor(PixelFormat::RGBA8Unorm, width, width, false);
        desc.usage = TextureUsage::ShaderRead;
        desc.resourceOptions = ResourceOptions::StorageModeShared;
        auto output = device->newBuffer(count * stride, ResourceOptions::StorageModeShared);
        std::vector<unsigned char> data(stride);
        std::vector<unsigned char> bytes(count * stride);
        double issued = 0, ready = 0;
        int rounds = validate ? 2 : 16;
        auto start = std::chrono::steady_clock::now();
        for (int i = 0; i < rounds; ++i) {
            auto batch = std::chrono::steady_clock::now();
            auto commands = queue->commandBuffer();
            auto blit = commands->blitCommandEncoder();
            std::vector<std::shared_ptr<Texture>> live;
            for (size_t j = 0; j < count; ++j) {
                if (j % 8 == 0) device->newTexture(desc);
                auto texture = device->newTexture(desc);
                live.push_back(texture);
                for (size_t k = 0; k < stride; ++k)
                    data[k] = static_cast<unsigned char>(i + 3*j + k);
                texture->replaceRegion(Region::make2D(0, 0, width, width), 0, data.data(), width*4);
                blit->copy(texture, 0, 0, Origin{0,0,0}, Size{width,width,1}, output, j*stride, width*4, stride);
            }
            blit->endEncoding();
            issued += std::chrono::duration<double>(std::chrono::steady_clock::now()-batch).count();
            commands->commit();
            commands->waitUntilCompleted();
            ready += std::chrono::duration<double>(std::chrono::steady_clock::now()-batch).count();
            std::memcpy(bytes.data(), output->contents(), bytes.size());
            for (size_t j = 0; j < count; ++j) {
                for (size_t k = 0; k < stride; ++k) {
                    if (bytes[j*stride+k] != static_cast<unsigned char>(i + 3*j + k)) {
                        ++failures;
                        break;
                    }
                }
            }
        }
        double elapsed = std::chrono::duration<double>(std::chrono::steady_clock::now()-start).count();
        std::printf("%s textures=%zu incorrect=%d ms_per_batch=%.3f encode_ms=%.3f complete_ms=%.3f\n", failures?"FAIL":"PASS", count*rounds, failures, elapsed*1000/rounds, issued*1000/rounds, ready*1000/rounds);
        polling.store(false);
        device->wakeupEventLoop();
        worker.join();
    }
    Indium::finit();
    return failures ? 1 : 0;
}
