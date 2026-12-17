#include <indium/indium.hpp>
#include <atomic>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <thread>

int main() {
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
        auto desc = Indium::TextureDescriptor::texture2DDescriptor(Indium::PixelFormat::RGBA8Unorm, 512, 256, true);
        desc.mipmapLevelCount = 10;
        desc.usage = Indium::TextureUsage::RenderTarget | Indium::TextureUsage::ShaderRead;
        auto texture = device->newTexture(desc);
        auto last = texture->newTextureView(desc.pixelFormat, Indium::TextureType::e2D,
                Indium::Range<size_t>{9,1}, Indium::Range<size_t>{0,1});
        auto output = device->newBuffer(256, Indium::ResourceOptions::StorageModeShared);
        const int rounds = validate ? 8 : 144;
        auto start = std::chrono::steady_clock::now();
        for (int i = 0; i < rounds; ++i) {
            Indium::RenderPassDescriptor pass{};
            pass.colorAttachments.emplace_back();
            auto& target = pass.colorAttachments.back();
            target.texture = texture;
            target.loadAction = Indium::LoadAction::Clear;
            target.storeAction = Indium::StoreAction::Store;
            target.clearColor = Indium::ClearColor(i&1, 0, !(i&1), 1);
            auto commands = queue->commandBuffer();
            auto render = commands->renderCommandEncoder(pass);
            render->endEncoding();
            auto blit = commands->blitCommandEncoder();
            blit->generateMipmapsForTexture(texture);
            blit->copy(last, 0, 0, Indium::Origin{0,0,0}, Indium::Size{1,1,1}, output, 0, 256, 256);
            blit->endEncoding();
            commands->commit();
            commands->waitUntilCompleted();
            const auto* pixel = static_cast<const unsigned char*>(output->contents());
            if (pixel[0] != ((i&1) ? 255 : 0) || pixel[1] || pixel[2] != ((i&1) ? 0 : 255) || pixel[3] != 255)
                ++failures;
        }
        double elapsed = std::chrono::duration<double>(std::chrono::steady_clock::now()-start).count();
        std::printf("%s levels=10 frames=%d incorrect=%d ms_per_chain=%.3f\n", failures?"FAIL":"PASS", rounds, failures, elapsed*1000/rounds);
        polling.store(false);
        device->wakeupEventLoop();
        worker.join();
    }
    Indium::finit();
    return failures ? 1 : 0;
}
