# Keep rules for R8 (release and benchmark). Most libraries bring their own (kotlinx.serialization,
# OkHttp, Ktor, WorkManager, Media3, SQLDelight, Coil); only what R8 can't see goes here.

# llama.cpp: the native library finds these by name (Java_gives_robert_lgtv_ai_impl_LlamaBridge_*).
-keep class gives.robert.lgtv.ai.impl.LlamaBridge { native <methods>; }

# Readable crash stack traces (the mapping file turns them back into names).
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
