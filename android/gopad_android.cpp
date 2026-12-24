// GoPad on Android: tells the loading screen how far importing is. The build puts this file into Godot's platform/android folder.

#ifdef TOOLS_ENABLED

#include <jni.h>

#include <atomic>

extern void (*gopad_progress)(const char *p_label, float p_part); // in editor_node.cpp

static std::atomic<float> gopad_part{ -1 }; // 0 to 1; below 0 is not known

static struct GoPadListen {
	GoPadListen() {
		gopad_progress = [](const char *p_label, float p_part) { gopad_part = p_part; };
	}
} gopad_listen;

extern "C" JNIEXPORT jfloat JNICALL Java_org_gopad_editor_EditorActivity_progress(JNIEnv *p_env, jobject p_self) {
	return gopad_part;
}

#endif // TOOLS_ENABLED
