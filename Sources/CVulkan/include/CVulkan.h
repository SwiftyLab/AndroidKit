// Vulkan with the Android surface extension. Empty on other platforms.
#pragma once
#ifdef __ANDROID__
#define VK_USE_PLATFORM_ANDROID_KHR 1
#include <vulkan/vulkan.h>
#endif
