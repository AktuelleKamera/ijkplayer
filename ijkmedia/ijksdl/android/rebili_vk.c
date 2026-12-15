// ReBili optional Vulkan 1.0 compute + transfer presenter. Owned by one locked SDL_Vout.
#define VK_NO_PROTOTYPES
#define VK_USE_PLATFORM_ANDROID_KHR
#include <vulkan/vulkan.h>
#include <dlfcn.h>
#include "ijksdl_android_jni.h"
#include <stdlib.h>
#include <string.h>
#include "ijksdl/ijksdl_log.h"
#include "ijksdl/ijksdl_fourcc.h"
#include "ijksdl/ijksdl_vout.h"
#include <android/native_window.h>

#define API(X)                                                                                             \
    X(DestroyInstance)                                                                                     \
    X(CreateAndroidSurfaceKHR) X(DestroySurfaceKHR) X(EnumeratePhysicalDevices)                            \
        X(GetPhysicalDeviceQueueFamilyProperties) X(GetPhysicalDeviceSurfaceSupportKHR) X(                 \
            GetPhysicalDeviceSurfaceCapabilitiesKHR) X(GetPhysicalDeviceSurfaceFormatsKHR)                 \
            X(GetPhysicalDeviceMemoryProperties) X(CreateDevice) X(DestroyDevice) X(GetDeviceQueue) X(     \
                CreateSwapchainKHR) X(DestroySwapchainKHR) X(GetSwapchainImagesKHR) X(AcquireNextImageKHR) \
                X(CreateBuffer) X(GetBufferMemoryRequirements) X(AllocateMemory) X(BindBufferMemory)       \
                    X(MapMemory) X(UnmapMemory) X(DestroyBuffer) X(FreeMemory) X(CreateShaderModule)       \
                        X(DestroyShaderModule) X(CreateDescriptorSetLayout) X(DestroyDescriptorSetLayout)  \
                            X(CreatePipelineLayout) X(DestroyPipelineLayout) X(CreateComputePipelines)     \
                                X(DestroyPipeline) X(CreateDescriptorPool) X(DestroyDescriptorPool) X(     \
                                    AllocateDescriptorSets) X(UpdateDescriptorSets) X(CreateCommandPool)   \
                                    X(DestroyCommandPool) X(AllocateCommandBuffers) X(BeginCommandBuffer)  \
                                        X(EndCommandBuffer) X(CmdBindPipeline) X(CmdBindDescriptorSets)    \
                                            X(CmdPushConstants) X(CmdDispatch) X(CmdPipelineBarrier)       \
                                                X(CmdCopyBufferToImage) X(CreateSemaphore)                 \
                                                    X(DestroySemaphore) X(CreateFence) X(DestroyFence)     \
                                                        X(WaitForFences) X(ResetFences) X(QueueSubmit)     \
                                                            X(QueuePresentKHR) X(DeviceWaitIdle)
#define FIELD(n) PFN_vk##n n;
#define OK(x)                                                                                              \
    do {                                                                                                   \
        if ((x) != VK_SUCCESS)                                                                             \
            return 0;                                                                                      \
    } while (0)
#define MAX_IMAGES 8
typedef struct RBVK {
    API(FIELD)
    void *lib;
    VkInstance instance;
    VkSurfaceKHR surface;
    VkPhysicalDevice gpu;
    VkDevice d;
    VkQueue queue;
    VkSwapchainKHR chain;
    VkImage image[MAX_IMAGES];
    VkSemaphore acquire, ready[MAX_IMAGES];
    VkFence fence;
    VkBuffer buf[2];
    VkDeviceMemory mem[2];
    uint8_t *mapped;
    VkDescriptorSetLayout layout;
    VkDescriptorPool pool;
    VkPipelineLayout pl;
    VkPipeline pipeline;
    VkCommandPool commands;
    VkCommandBuffer cmd[MAX_IMAGES];
    int32_t frame[5];
    int started;
} RBVK;

__attribute__((visibility("hidden"))) void rbvk_close(RBVK **slot) {
    RBVK *v = *slot;
    if (!v)
        return;
    *slot = NULL;
    VkDevice d = v->d;
    if (d) {
        v->DeviceWaitIdle(d);
        if (v->commands)
            v->DestroyCommandPool(d, v->commands, NULL);
        if (v->fence)
            v->DestroyFence(d, v->fence, NULL);
        if (v->acquire)
            v->DestroySemaphore(d, v->acquire, NULL);
        for (int i = 0; i < MAX_IMAGES; i++)
            if (v->ready[i])
                v->DestroySemaphore(d, v->ready[i], NULL);
        if (v->pipeline)
            v->DestroyPipeline(d, v->pipeline, NULL);
        if (v->pl)
            v->DestroyPipelineLayout(d, v->pl, NULL);
        if (v->pool)
            v->DestroyDescriptorPool(d, v->pool, NULL);
        if (v->layout)
            v->DestroyDescriptorSetLayout(d, v->layout, NULL);
        if (v->mapped)
            v->UnmapMemory(d, v->mem[0]);
        for (int i = 0; i < 2; i++) {
            if (v->buf[i])
                v->DestroyBuffer(d, v->buf[i], NULL);
            if (v->mem[i])
                v->FreeMemory(d, v->mem[i], NULL);
        }
        if (v->chain)
            v->DestroySwapchainKHR(d, v->chain, NULL);
        v->DestroyDevice(d, NULL);
    }
    if (v->surface)
        v->DestroySurfaceKHR(v->instance, v->surface, NULL);
    if (v->instance && v->DestroyInstance)
        v->DestroyInstance(v->instance, NULL);
    if (v->lib)
        dlclose(v->lib);
    free(v);
}

static int init(RBVK *v, ANativeWindow *window, int w, int h, int dw, int dh) {
    if (SDL_Android_GetApiLevel() < 24)
        return 0;
    v->lib = dlopen("libvulkan.so", RTLD_NOW | RTLD_LOCAL);
    if (!v->lib)
        return 0;
    PFN_vkGetInstanceProcAddr get = (PFN_vkGetInstanceProcAddr)dlsym(v->lib, "vkGetInstanceProcAddr");
    if (!get)
        return 0;
    PFN_vkCreateInstance create = (PFN_vkCreateInstance)get(NULL, "vkCreateInstance");
    if (!create)
        return 0;
    const char *ext[] = {"VK_KHR_surface", "VK_KHR_android_surface"};
    VkInstanceCreateInfo ci = {VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .enabledExtensionCount = 2,
                               .ppEnabledExtensionNames = ext};
    OK(create(&ci, NULL, &v->instance));
#define LOAD(n)                                                                                            \
    v->n = (PFN_vk##n)get(v->instance, "vk" #n);                                                           \
    if (!v->n)                                                                                             \
        return 0;
    API(LOAD)
    VkAndroidSurfaceCreateInfoKHR ac = {VK_STRUCTURE_TYPE_ANDROID_SURFACE_CREATE_INFO_KHR,
                                        .window = window};
    OK(v->CreateAndroidSurfaceKHR(v->instance, &ac, NULL, &v->surface));
    uint32_t count = 1;
    VkResult r = v->EnumeratePhysicalDevices(v->instance, &count, &v->gpu);
    if ((r != VK_SUCCESS && r != VK_INCOMPLETE) || !count)
        return 0;
    VkQueueFamilyProperties families[16];
    count = 16;
    v->GetPhysicalDeviceQueueFamilyProperties(v->gpu, &count, families);
    uint32_t q = 0;
    for (; q < count; q++) {
        VkBool32 present = 0;
        OK(v->GetPhysicalDeviceSurfaceSupportKHR(v->gpu, q, v->surface, &present));
        if (present && (families[q].queueFlags & VK_QUEUE_COMPUTE_BIT))
            break;
    }
    if (q == count)
        return 0;
    VkSurfaceCapabilitiesKHR caps;
    OK(v->GetPhysicalDeviceSurfaceCapabilitiesKHR(v->gpu, v->surface, &caps));
    if (!(caps.supportedUsageFlags & VK_IMAGE_USAGE_TRANSFER_DST_BIT) ||
        caps.currentTransform != VK_SURFACE_TRANSFORM_IDENTITY_BIT_KHR || caps.currentExtent.width != dw ||
        caps.currentExtent.height != dh)
        return 0;
    VkSurfaceFormatKHR formats[32];
    count = 32;
    OK(v->GetPhysicalDeviceSurfaceFormatsKHR(v->gpu, v->surface, &count, formats));
    uint32_t k = 0;
    for (; k < count; k++)
        if (formats[k].colorSpace == VK_COLOR_SPACE_SRGB_NONLINEAR_KHR &&
            (formats[k].format == VK_FORMAT_R8G8B8A8_UNORM ||
             formats[k].format == VK_FORMAT_B8G8R8A8_UNORM))
            break;
    if (k == count)
        return 0;
    float priority = 1;
    VkDeviceQueueCreateInfo queue = {VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, .queueFamilyIndex = q,
                                     .queueCount = 1, .pQueuePriorities = &priority};
    const char *swap = "VK_KHR_swapchain";
    VkDeviceCreateInfo dc = {VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO, .queueCreateInfoCount = 1,
                             .pQueueCreateInfos = &queue, .enabledExtensionCount = 1,
                             .ppEnabledExtensionNames = &swap};
    OK(v->CreateDevice(v->gpu, &dc, NULL, &v->d));
    VkDevice d = v->d;
    v->GetDeviceQueue(d, q, 0, &v->queue);
    VkSwapchainCreateInfoKHR sc = {VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR,
                                   .surface = v->surface,
                                   .minImageCount = caps.minImageCount,
                                   .imageFormat = formats[k].format,
                                   .imageColorSpace = formats[k].colorSpace,
                                   .imageExtent = caps.currentExtent,
                                   .imageArrayLayers = 1,
                                   .imageUsage = VK_IMAGE_USAGE_TRANSFER_DST_BIT,
                                   .preTransform = caps.currentTransform,
                                   .compositeAlpha =
                                       caps.supportedCompositeAlpha & -caps.supportedCompositeAlpha,
                                   .presentMode = VK_PRESENT_MODE_FIFO_KHR,
                                   .clipped = VK_TRUE};
    OK(v->CreateSwapchainKHR(d, &sc, NULL, &v->chain));
    count = MAX_IMAGES;
    OK(v->GetSwapchainImagesKHR(d, v->chain, &count, v->image));
    if (!count)
        return 0;
    v->frame[0] = w;
    v->frame[1] = h;
    v->frame[2] = dw;
    v->frame[3] = dh;
    v->frame[4] = formats[k].format == VK_FORMAT_B8G8R8A8_UNORM;
    VkPhysicalDeviceMemoryProperties mp;
    v->GetPhysicalDeviceMemoryProperties(v->gpu, &mp);
    VkDescriptorBufferInfo info[2];
    VkDescriptorSetLayoutBinding bindings[2];
    for (int i = 0; i < 2; i++) {
        VkBufferCreateInfo b = {
            VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, .size = i ? dw * dh * 4 : ((w * h * 3 / 2 + 3) & ~3),
            .usage = VK_BUFFER_USAGE_STORAGE_BUFFER_BIT | (i ? VK_BUFFER_USAGE_TRANSFER_SRC_BIT : 0)};
        OK(v->CreateBuffer(d, &b, NULL, &v->buf[i]));
        VkMemoryRequirements req;
        v->GetBufferMemoryRequirements(d, v->buf[i], &req);
        uint32_t flags = i ? VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT
                           : VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
        uint32_t t = 0;
        for (; t < mp.memoryTypeCount; t++)
            if ((req.memoryTypeBits & (1u << t)) && (mp.memoryTypes[t].propertyFlags & flags) == flags)
                break;
        if (t == mp.memoryTypeCount)
            return 0;
        VkMemoryAllocateInfo alloc = {VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, NULL, req.size, t};
        OK(v->AllocateMemory(d, &alloc, NULL, &v->mem[i]));
        OK(v->BindBufferMemory(d, v->buf[i], v->mem[i], 0));
        info[i] = (VkDescriptorBufferInfo){v->buf[i], 0, b.size};
        bindings[i] = (VkDescriptorSetLayoutBinding){i, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 1,
                                                     VK_SHADER_STAGE_COMPUTE_BIT, NULL};
    }
    OK(v->MapMemory(d, v->mem[0], 0, VK_WHOLE_SIZE, 0, (void **)&v->mapped));
    VkDescriptorSetLayoutCreateInfo dl = {VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
                                          .bindingCount = 2, .pBindings = bindings};
    OK(v->CreateDescriptorSetLayout(d, &dl, NULL, &v->layout));
    VkDescriptorPoolSize ps = {VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 2};
    VkDescriptorPoolCreateInfo pc = {VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, .maxSets = 1,
                                     .poolSizeCount = 1, .pPoolSizes = &ps};
    OK(v->CreateDescriptorPool(d, &pc, NULL, &v->pool));
    VkDescriptorSet set;
    VkDescriptorSetAllocateInfo da = {VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, NULL, v->pool, 1,
                                      &v->layout};
    OK(v->AllocateDescriptorSets(d, &da, &set));
    VkWriteDescriptorSet write = {VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = set,
                                  .descriptorCount = 2, .descriptorType = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER,
                                  .pBufferInfo = info};
    v->UpdateDescriptorSets(d, 1, &write, 0, NULL);
    VkPushConstantRange range = {VK_SHADER_STAGE_COMPUTE_BIT, 0, sizeof(v->frame)};
    VkPipelineLayoutCreateInfo pl = {VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO, .setLayoutCount = 1,
                                     .pSetLayouts = &v->layout, .pushConstantRangeCount = 1,
                                     .pPushConstantRanges = &range};
    OK(v->CreatePipelineLayout(d, &pl, NULL, &v->pl));
    static const uint32_t code[] =
#include "rebili.comp.inc"
        ;
    VkShaderModuleCreateInfo sm = {VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO, .codeSize = sizeof(code),
                                   .pCode = code};
    VkShaderModule shader;
    OK(v->CreateShaderModule(d, &sm, NULL, &shader));
    VkComputePipelineCreateInfo cp = {VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO, .layout = v->pl,
                                      .stage = {VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO,
                                                .stage = VK_SHADER_STAGE_COMPUTE_BIT, .module = shader,
                                                .pName = "main"}};
    r = v->CreateComputePipelines(d, VK_NULL_HANDLE, 1, &cp, NULL, &v->pipeline);
    v->DestroyShaderModule(d, shader, NULL);
    OK(r);
    VkCommandPoolCreateInfo pool = {VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, .queueFamilyIndex = q};
    OK(v->CreateCommandPool(d, &pool, NULL, &v->commands));
    VkCommandBufferAllocateInfo ca = {VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, NULL, v->commands,
                                      VK_COMMAND_BUFFER_LEVEL_PRIMARY, count};
    OK(v->AllocateCommandBuffers(d, &ca, v->cmd));
    VkSemaphoreCreateInfo sem = {VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO};
    OK(v->CreateSemaphore(d, &sem, NULL, &v->acquire));
    VkFenceCreateInfo fence = {VK_STRUCTURE_TYPE_FENCE_CREATE_INFO, .flags = VK_FENCE_CREATE_SIGNALED_BIT};
    OK(v->CreateFence(d, &fence, NULL, &v->fence));
    for (uint32_t i = 0; i < count; i++) {
        OK(v->CreateSemaphore(d, &sem, NULL, &v->ready[i]));
        VkCommandBuffer cmd = v->cmd[i];
        VkCommandBufferBeginInfo begin = {VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO};
        OK(v->BeginCommandBuffer(cmd, &begin));
        v->CmdBindPipeline(cmd, VK_PIPELINE_BIND_POINT_COMPUTE, v->pipeline);
        v->CmdBindDescriptorSets(cmd, VK_PIPELINE_BIND_POINT_COMPUTE, v->pl, 0, 1, &set, 0, NULL);
        v->CmdPushConstants(cmd, v->pl, VK_SHADER_STAGE_COMPUTE_BIT, 0, sizeof(v->frame), v->frame);
        v->CmdDispatch(cmd, (dw + 7) / 8, (dh + 7) / 8, 1);
        VkMemoryBarrier m = {VK_STRUCTURE_TYPE_MEMORY_BARRIER, NULL, VK_ACCESS_SHADER_WRITE_BIT,
                             VK_ACCESS_TRANSFER_READ_BIT};
        VkImageMemoryBarrier b = {VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER,
                                  .dstAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT,
                                  .oldLayout = VK_IMAGE_LAYOUT_UNDEFINED,
                                  .newLayout = VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
                                  .srcQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED,
                                  .dstQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED,
                                  .image = v->image[i],
                                  .subresourceRange = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1}};
        v->CmdPipelineBarrier(cmd, VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT | VK_PIPELINE_STAGE_TRANSFER_BIT,
                              VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 1, &m, 0, NULL, 1, &b);
        VkBufferImageCopy region = {.imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1},
                                    .imageExtent = {dw, dh, 1}};
        v->CmdCopyBufferToImage(cmd, v->buf[1], v->image[i], b.newLayout, 1, &region);
        b.srcAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT;
        b.dstAccessMask = 0;
        b.oldLayout = b.newLayout;
        b.newLayout = VK_IMAGE_LAYOUT_PRESENT_SRC_KHR;
        v->CmdPipelineBarrier(cmd, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT, 0,
                              0, NULL, 0, NULL, 1, &b);
        OK(v->EndCommandBuffer(cmd));
    }
    ALOGI("[ReBili] Vulkan compute configured %dx%d -> %dx%d", w, h, dw, dh);
    return 1;
}

__attribute__((visibility("hidden"))) int rbvk_present(RBVK **slot, ANativeWindow *window,
                                                       SDL_VoutOverlay *o) {
    int w = o->w, h = o->h, dw = ANativeWindow_getWidth(window), dh = ANativeWindow_getHeight(window);
    if (w <= 0 || h <= 0 || dw <= 0 || dh <= 0 || ((w | h) & 1) || w > 4096 || h > 4096 || dw > 4096 ||
        dh > 4096 || !o->pixels || !o->pitches || o->planes != 3 ||
        (o->sar_num > 0 && o->sar_den > 0 && o->sar_num != o->sar_den))
        return 0;
    // Preserve the existing GLES fit/crop policy on surfaces with a different aspect ratio.
    if (abs(w * dh - h * dw) > w + h)
        return 0;
    RBVK *v = *slot;
    if (v && (v->frame[0] != w || v->frame[1] != h || v->frame[2] != dw || v->frame[3] != dh)) {
        rbvk_close(slot);
        v = NULL;
    }
    if (!v) {
        v = *slot = calloc(1, sizeof(*v));
        if (!v || !init(v, window, w, h, dw, dh))
            return 0;
    }
    OK(v->WaitForFences(v->d, 1, &v->fence, VK_TRUE, 100000000ULL));
    uint8_t *dst = v->mapped;
    for (int i = 0; i < 3; i++) {
        int plane = (i && o->format == SDL_FCC_YV12) ? 3 - i : i;
        int stride = o->pitches[plane], width = i ? w / 2 : w, height = i ? h / 2 : h;
        if (stride < width || !o->pixels[plane])
            return 0;
        for (int y = 0; y < height; y++, dst += width)
            memcpy(dst, o->pixels[plane] + y * stride, width);
    }
    uint32_t idx;
    VkResult r = v->AcquireNextImageKHR(v->d, v->chain, 100000000ULL, v->acquire, VK_NULL_HANDLE, &idx);
    if (r != VK_SUCCESS && r != VK_SUBOPTIMAL_KHR)
        return 0;
    OK(v->ResetFences(v->d, 1, &v->fence));
    VkPipelineStageFlags stage = VK_PIPELINE_STAGE_TRANSFER_BIT;
    VkSubmitInfo submit = {
        VK_STRUCTURE_TYPE_SUBMIT_INFO, NULL, 1, &v->acquire, &stage, 1, &v->cmd[idx], 1, &v->ready[idx]};
    OK(v->QueueSubmit(v->queue, 1, &submit, v->fence));
    VkPresentInfoKHR present = {
        VK_STRUCTURE_TYPE_PRESENT_INFO_KHR, NULL, 1, &v->ready[idx], 1, &v->chain, &idx, NULL};
    r = v->QueuePresentKHR(v->queue, &present);
    if (r != VK_SUCCESS && r != VK_SUBOPTIMAL_KHR)
        return 0;
    if (!v->started) {
        ALOGI("[ReBili] Vulkan first frame submitted");
        v->started = 1;
    }
    return 1;
}
