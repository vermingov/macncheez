// SPDX-License-Identifier: GPL-3.0-or-later
// Adapt a visible half4(float2, Layer, floats...) function to Iridium's
// compute entry point. The function itself comes from the caller at build time.
#include <llvm/Bitcode/BitcodeWriter.h>
#include <llvm/IR/IRBuilder.h>
#include <llvm/IR/InstIterator.h>
#include <llvm/IR/Verifier.h>
#include <llvm/IRReader/IRReader.h>
#include <llvm/Passes/PassBuilder.h>
#include <llvm/Support/SourceMgr.h>
#include <llvm/Transforms/Utils/Cloning.h>

using namespace llvm;

static void describeKernel(Function &kernel) {
    auto &ctx = kernel.getContext();
    auto number = [&](unsigned n) {
        return ConstantAsMetadata::get(ConstantInt::get(Type::getInt32Ty(ctx), n));
    };
    auto text = [&](StringRef s) { return MDString::get(ctx, s); };
    SmallVector<Metadata *> fields;
    auto argument = [&](StringRef kind, StringRef type, StringRef name,
                        std::initializer_list<Metadata *> extras) {
        SmallVector<Metadata *> items{number(fields.size()), text(kind)};
        items.append(extras);
        items.append({text("air.arg_type_name"), text(type), text("air.arg_name"), text(name)});
        fields.push_back(MDNode::get(ctx, items));
    };
    for (unsigned i = 0; i < 2; i++) {
        auto size = number(i ? 4 : 16);
        argument("air.buffer", i ? "float" : "float4", i ? "parameters" : "pixels",
                 {text("air.location_index"), number(i), number(1),
                  text(i ? "air.read" : "air.read_write"), text("air.arg_type_size"), size,
                  text("air.arg_type_align_size"), size});
    }
    argument("air.texture", "texture2d<half, sample>", "layer",
             {text("air.location_index"), number(0), number(1), text("air.sample")});
    argument("air.sampler", "sampler", "linear",
             {text("air.location_index"), number(0), number(1)});
    argument("air.thread_position_in_grid", "uint2", "pixel", {});
    kernel.getParent()->getOrInsertNamedMetadata("air.kernel")->addOperand(
        MDNode::get(ctx, {ValueAsMetadata::get(&kernel), MDNode::get(ctx, {}), MDNode::get(ctx, fields)}));
}

static bool stitch(Module &module, StringRef name, std::string &layout) {
    auto &ctx = module.getContext();
    IRBuilder<> b(ctx);
    auto *f = b.getFloatTy();
    auto *pair = FixedVectorType::get(f, 2);
    auto *rgba = FixedVectorType::get(f, 4);
    auto *layer = ArrayType::get(pair, 5);
    auto *device = b.getPtrTy(1);
    auto *visible = module.getNamedMetadata("air.visible");
    auto *entry = module.getFunction(name);
    if (!entry || !visible || entry->isDeclaration() || entry->isVarArg() ||
        entry->arg_size() < 3 || entry->getArg(0)->getType() != pair ||
        entry->getArg(2)->getType() != layer ||
        entry->getReturnType() != FixedVectorType::get(b.getHalfTy(), 4)) return false;
    bool listed = false;
    for (auto *node : visible->operands())
        if (node->getNumOperands() && node->getOperand(0) == ValueAsMetadata::get(entry)) listed = true;
    if (!listed) return false;
    auto *texture = dyn_cast<StructType>(entry->getArg(1)->getType());
    if (!texture || texture->isOpaque() || texture->getNumElements() != 1 ||
        texture->getElementType(0) != device) return false;
    auto *signature = FunctionType::get(b.getVoidTy(), {device, device, device, b.getPtrTy(2),
                                                        FixedVectorType::get(b.getInt32Ty(), 2)}, false);
    if (module.getNamedValue("darlingLayer")) return false;
    auto *kernel = Function::Create(signature, Function::ExternalLinkage, "darlingLayer", module);
    b.SetInsertPoint(BasicBlock::Create(ctx, "start", kernel));
    unsigned offset = 0;
    auto getFloat = [&]() {
        return b.CreateLoad(f, b.CreateGEP(f, kernel->getArg(1), b.getInt32(offset++)));
    };
    auto vec = [&](Value *x, Value *y) {
        return b.CreateInsertElement(b.CreateInsertElement(PoisonValue::get(pair), x, b.getInt32(0)), y, 1u);
    };
    Value *width = getFloat(), *height = getFloat(), *step = getFloat();
    auto *zero = ConstantFP::get(f, 0), *one = ConstantFP::get(f, 1), *half = ConstantFP::get(f, 0.5);
    auto *pixel = kernel->getArg(4);
    auto *x = b.CreateExtractElement(pixel, b.getInt32(0)), *y = b.CreateExtractElement(pixel, 1u);
    auto *index = b.CreateAdd(x, b.CreateMul(y, b.CreateFPToUI(width, b.getInt32Ty())));
    auto coordinate = [&](Value *i) {
        return b.CreateFMul(b.CreateFAdd(b.CreateUIToFP(i, f), half), step);
    };
    // Layer.sample maps point-space pixel centers into normalized texture space.
    auto *left = b.CreateFDiv(half, width), *top = b.CreateFDiv(half, height);
    Value *mapping = PoisonValue::get(layer);
    unsigned slot = 0;
    for (Value *v : {vec(b.CreateFDiv(one, b.CreateFMul(width, step)), zero),
                     vec(zero, b.CreateFDiv(one, b.CreateFMul(height, step))), vec(zero, zero),
                     vec(left, top), vec(b.CreateFSub(one, left), b.CreateFSub(one, top))})
        mapping = b.CreateInsertValue(mapping, v, slot++);
    SmallVector<Value *> args{vec(coordinate(x), coordinate(y)),
                              b.CreateInsertValue(PoisonValue::get(texture), kernel->getArg(2), 0), mapping};
    for (unsigned i = 3; i < entry->arg_size(); i++) {
        auto *type = entry->getArg(i)->getType();
        if (type == f) {
            layout += '1';
            args.push_back(getFloat());
        } else {
            auto *vector = dyn_cast<FixedVectorType>(type);
            if (!vector || vector->getElementType() != f || vector->getNumElements() > 4 ||
                vector->getNumElements() < 2) return false;
            layout += '0' + vector->getNumElements();
            Value *v = PoisonValue::get(vector);
            for (unsigned j = 0; j < vector->getNumElements(); j++)
                v = b.CreateInsertElement(v, getFloat(), j);
            args.push_back(v);
        }
    }
    auto *call = b.CreateCall(entry, args);
    call->setCallingConv(entry->getCallingConv());
    b.CreateStore(b.CreateFPExt(call, rgba), b.CreateGEP(rgba, kernel->getArg(0), index));
    b.CreateRetVoid();
    InlineFunctionInfo info;
    if (!InlineFunction(*call, info).isSuccess()) return false;
    // Bind SwiftUI's single, linearly sampled layer using the encoder's
    // sampler table. Iridium cannot use AIR's embedded constant samplers.
    for (auto &ins : instructions(kernel)) {
        auto *sample = dyn_cast<CallInst>(&ins);
        if (!sample || !sample->getCalledFunction() ||
            !sample->getCalledFunction()->getName().starts_with("air.sample_texture_2d.")) continue;
        if (sample->arg_size() < 2 || sample->getArgOperand(0)->getType() != device ||
            sample->getArgOperand(1)->getType() != b.getPtrTy(2)) return false;
        sample->setArgOperand(1, kernel->getArg(3));
    }
    module.eraseNamedMetadata(visible);
    if (auto *states = module.getNamedMetadata("air.sampler_states")) module.eraseNamedMetadata(states);
    entry->setLinkage(Function::InternalLinkage);
    describeKernel(*kernel);
    return true;
}

static void simplify(Module &module) {
    LoopAnalysisManager loops;
    FunctionAnalysisManager functions;
    CGSCCAnalysisManager callGraph;
    ModuleAnalysisManager modules;
    PassBuilder passes;
    passes.registerModuleAnalyses(modules);
    passes.registerCGSCCAnalyses(callGraph);
    passes.registerFunctionAnalyses(functions);
    passes.registerLoopAnalyses(loops);
    passes.crossRegisterProxies(loops, functions, callGraph, modules);
    ModulePassManager pipeline;
    cantFail(passes.parsePassPipeline(pipeline, "function(sroa,mem2reg,instcombine,simplifycfg,adce),globaldce"));
    pipeline.run(module, modules);
}

int main(int argc, char **argv) {
    if (argc != 2) return 1;
    LLVMContext ctx;
    SMDiagnostic error;
    auto module = parseIRFile("-", error, ctx);
    if (!module) { errs() << error.getMessage() << "\n"; return 2; }
    std::string layout;
    if (!stitch(*module, argv[1], layout)) {
        errs() << "Unsupported visible layer signature\n";
        return 3;
    }
    simplify(*module);
    if (verifyModule(*module, &errs())) return 4;
    outs() << layout << '\n';
    WriteBitcodeToFile(*module, outs());
}
