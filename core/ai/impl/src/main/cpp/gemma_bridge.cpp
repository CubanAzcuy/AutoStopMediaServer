// JNI bridge from LlamaBridge.kt to llama.cpp: load a .gguf model, answer one prompt at a time,
// free it. Each answer is single-turn (no chat history), but the start of the prompt the model has
// already read is kept: prompts that share it (the same instructions and examples every time)
// only read what's new, which is most of the time on a slow TV chip.
#include <jni.h>
#include <android/log.h>

#include <algorithm>
#include <string>
#include <vector>

#include "llama.h"

#define LOG_TAG "GemmaBridge"
#define LOG_INFO(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOG_ERROR(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

namespace {

// One loaded model and its context; LlamaBridge holds a pointer to it as a Long.
struct LoadedModel {
    llama_model *model = nullptr;
    llama_context *context = nullptr;
    // What's in the context's memory now, in order: the last prompt and its answer.
    std::vector<llama_token> remembered;
};

long long nowMs() {
    return llama_time_us() / 1000;
}

std::string toString(JNIEnv *env, jstring text) {
    const char *chars = env->GetStringUTFChars(text, nullptr);
    std::string result(chars);
    env->ReleaseStringUTFChars(text, chars);
    return result;
}

// The answer as UTF-8 bytes: Kotlin decodes them (JNI's own strings can't hold every character).
jbyteArray toBytes(JNIEnv *env, const std::string &text) {
    jbyteArray bytes = env->NewByteArray(static_cast<jsize>(text.size()));
    env->SetByteArrayRegion(bytes, 0, static_cast<jsize>(text.size()), reinterpret_cast<const jbyte *>(text.data()));
    return bytes;
}

std::vector<llama_token> tokenize(const llama_vocab *vocab, const std::string &prompt) {
    // First ask how many tokens it needs (a negative count), then fill them in.
    int needed = -llama_tokenize(vocab, prompt.c_str(), static_cast<int32_t>(prompt.size()), nullptr, 0, true, true);
    std::vector<llama_token> tokens(needed > 0 ? needed : 0);
    int count = llama_tokenize(vocab, prompt.c_str(), static_cast<int32_t>(prompt.size()), tokens.data(),
                               static_cast<int32_t>(tokens.size()), true, true);
    tokens.resize(count > 0 ? count : 0);
    return tokens;
}

// Feeds [tokens] to the model at positions from [start]; the last one's next-token odds are kept
// for the sampler. Returns llama_process's result (0 = done).
int feed(llama_context *context, llama_batch_ext *batch, const llama_token *tokens, int count, llama_pos start) {
    llama_batch_ext_clear(batch);
    for (int offset = 0; offset < count; ++offset) {
        int32_t index = llama_batch_ext_add_token(batch, 0, tokens[offset]);
        if (index < 0) return index;
        llama_pos position = start + offset;
        llama_batch_ext_set_pos(batch, index, &position);
        if (offset == count - 1) llama_batch_ext_set_output_logits(batch, index, true);
    }
    return llama_process(context, LLAMA_PROCESS_TYPE_DECODE, batch);
}

llama_sampler *samplerFor(float temperature) {
    llama_sampler *chain = llama_sampler_chain_init(llama_sampler_chain_default_params());
    if (temperature <= 0.0f) {
        // Always the likeliest token: the steadiest answers from a small model.
        llama_sampler_chain_add(chain, llama_sampler_init_greedy());
    } else {
        llama_sampler_chain_add(chain, llama_sampler_init_top_k(40));
        llama_sampler_chain_add(chain, llama_sampler_init_temp(temperature));
        llama_sampler_chain_add(chain, llama_sampler_init_dist(LLAMA_DEFAULT_SEED));
    }
    return chain;
}

}  // namespace

extern "C" JNIEXPORT jlong JNICALL
Java_gives_robert_lgtv_ai_impl_LlamaBridge_nativeLoad(JNIEnv *env, jobject, jstring path, jint contextSize, jint batchSize,
                                                 jint threads) {
    llama_backend_init();
    std::string modelPath = toString(env, path);

    llama_model_params modelParams = llama_model_default_params();
    // Mapped from the file, not copied into memory: the box pages it in as it's used.
    modelParams.load_mode = LLAMA_LOAD_MODE_MMAP;
    llama_model *model = llama_model_load_from_file(modelPath.c_str(), modelParams);
    if (model == nullptr) {
        LOG_ERROR("couldn't load %s", modelPath.c_str());
        return 0;
    }

    llama_context_params contextParams = llama_context_default_params();
    contextParams.n_ctx = static_cast<uint32_t>(contextSize);
    contextParams.n_batch = static_cast<uint32_t>(batchSize);
    contextParams.n_ubatch = static_cast<uint32_t>(batchSize);
    contextParams.n_threads = threads;
    contextParams.n_threads_batch = threads;
    llama_context *context = llama_init_from_model(model, contextParams);
    if (context == nullptr) {
        LOG_ERROR("couldn't make a context of %d tokens", contextSize);
        llama_model_free(model);
        return 0;
    }
    LOG_INFO("loaded %s (context %d, batch %d, %d threads)", modelPath.c_str(), contextSize, batchSize, threads);
    return reinterpret_cast<jlong>(new LoadedModel{model, context});
}

extern "C" JNIEXPORT jbyteArray JNICALL
Java_gives_robert_lgtv_ai_impl_LlamaBridge_nativeGenerate(JNIEnv *env, jobject, jlong handle, jstring jprompt,
                                                     jint maxTokens, jfloat temperature) {
    auto *loaded = reinterpret_cast<LoadedModel *>(handle);
    if (loaded == nullptr) return toBytes(env, "");

    const llama_vocab *vocab = llama_model_get_vocab(loaded->model);
    std::vector<llama_token> tokens = tokenize(vocab, toString(env, jprompt));
    int contextSize = static_cast<int>(llama_n_ctx(loaded->context));
    if (tokens.empty() || static_cast<int>(tokens.size()) + maxTokens > contextSize) {
        LOG_ERROR("prompt of %zu tokens doesn't fit a context of %d", tokens.size(), contextSize);
        return toBytes(env, "");
    }

    // Keep the part of memory this prompt starts with; forget everything after it (the last
    // answer, the last description). At least the final token is read again: its odds start the answer.
    size_t kept = 0;
    while (kept < loaded->remembered.size() && kept < tokens.size() - 1 && loaded->remembered[kept] == tokens[kept]) kept++;
    llama_memory_t memory = llama_get_memory(loaded->context);
    if (kept == 0) {
        llama_memory_clear(memory, true);
    } else {
        llama_memory_seq_rm(memory, 0, static_cast<llama_pos>(kept), -1);
    }
    loaded->remembered.assign(tokens.begin(), tokens.begin() + static_cast<long>(kept));
    long long started = nowMs();

    llama_batch_ext *batch = llama_batch_ext_init(loaded->context);
    // The prompt in chunks of the batch size (a small batch keeps the memory peak low).
    const int chunk = static_cast<int>(llama_n_batch(loaded->context));
    const int promptSize = static_cast<int>(tokens.size());
    for (int start = static_cast<int>(kept); start < promptSize; start += chunk) {
        int count = std::min(chunk, promptSize - start);
        if (feed(loaded->context, batch, tokens.data() + start, count, start) != 0) {
            LOG_ERROR("couldn't read the prompt");
            llama_batch_ext_free(batch);
            loaded->remembered.clear();
            llama_memory_clear(memory, true);
            return toBytes(env, "");
        }
    }
    loaded->remembered = tokens;
    long long promptRead = nowMs();
    auto position = static_cast<llama_pos>(promptSize);

    llama_sampler *sampler = samplerFor(temperature);
    std::string answer;
    int answered = 0;
    char piece[256];
    for (int generated = 0; generated < maxTokens; ++generated) {
        llama_token token = llama_sampler_sample(sampler, loaded->context, -1);
        if (llama_vocab_is_eog(vocab, token)) break;
        int length = llama_token_to_piece(vocab, token, piece, sizeof(piece), 0, false);
        if (length > 0) answer.append(piece, static_cast<size_t>(length));
        if (feed(loaded->context, batch, &token, 1, position++) != 0) break;
        loaded->remembered.push_back(token);
        answered++;
    }
    llama_sampler_free(sampler);
    llama_batch_ext_free(batch);
    LOG_INFO("prompt %d tokens (%zu remembered, %d read) in %lld ms; answer %d tokens in %lld ms",
             promptSize, kept, promptSize - static_cast<int>(kept), promptRead - started, answered, nowMs() - promptRead);
    return toBytes(env, answer);
}

extern "C" JNIEXPORT void JNICALL
Java_gives_robert_lgtv_ai_impl_LlamaBridge_nativeFree(JNIEnv *, jobject, jlong handle) {
    auto *loaded = reinterpret_cast<LoadedModel *>(handle);
    if (loaded == nullptr) return;
    llama_free(loaded->context);
    llama_model_free(loaded->model);
    delete loaded;
}
