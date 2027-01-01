#if os(Android)
import Android
import CAndroidNDK
import CVulkan
import Compositor
import Rasterizer

/// Draws frames into an `ANativeWindow` with Vulkan: every `DrawItem` is one instance of a quad whose
/// fragment shader (`Shaders/quad.frag`) does what `SoftwareRenderer` does on the CPU.
///
/// When the APK carries `libVkLayer_khronos_validation.so` (`make apk VALIDATION=1`), the presenter
/// enables Khronos' validation layer and logs its warnings and errors to logcat.
///
/// Groups (`DrawItem.Fill.group`: layers with filters, or isolated for their opacity) are drawn first, each into an
/// offscreen target of the window's format, then filtered pass by pass into other targets (a color matrix, or a
/// Gaussian blur's two directions, on a copy halved for wide blurs), and sampled by the items that show them.
///
/// Two frames are in flight. Each frame's instance data and texture uploads go in host-visible buffers
/// that belong to its frame slot and grow as needed. Textures are cached by `Texture.id`, re-uploaded
/// when `Texture.version` changes, and released a few frames after they were last drawn.
public final class VulkanPresenter {
    public var name: String { "vulkan" }

    private static let framesInFlight = 2
    /// Frames a texture may go undrawn before it's released.
    private static let textureLifetime = 4
    private static let instanceFloats = 48

    private let window: OpaquePointer
    private var instance: VkInstance?
    private var surface: VkSurfaceKHR?
    private var physicalDevice: VkPhysicalDevice?
    private var device: VkDevice?
    private var queue: VkQueue?
    private var queueFamily: UInt32 = 0
    private var memoryProperties = VkPhysicalDeviceMemoryProperties()
    private var maxImageDimension: Int = 4096
    private var surfaceFormat = VkSurfaceFormatKHR()

    private var renderPass: VkRenderPass?
    /// For frames with backdrops (blurs behind visual effect views), drawing stops at each backdrop to copy
    /// what's drawn so far: these passes leave the image ready to copy, and pick up where the last one ended.
    private var renderPassClearToCopy: VkRenderPass?
    private var renderPassLoadToCopy: VkRenderPass?
    private var renderPassLoadToPresent: VkRenderPass?
    /// Draws a group (a filtered or isolated layer) into an offscreen target, which later passes sample.
    private var renderPassOffscreen: VkRenderPass?
    /// Whether the window's format can be drawn into and sampled, for groups; if not, the CPU draws them.
    private var groupsSupported = false
    /// Frames an offscreen target may go unused in its frame slot before it's released.
    private static let targetLifetime = 30
    /// Whether the device can copy the swapchain image into a mipmapped texture; if not, backdrops are drawn
    /// as a frosted tint.
    private var backdropSupported = false
    private var mipSampler: VkSampler?
    private var setLayout: VkDescriptorSetLayout?
    private var pipelineLayout: VkPipelineLayout?
    private var pipeline: VkPipeline?
    private var linearSampler: VkSampler?
    private var nearestSampler: VkSampler?
    private var descriptorPools: [VkDescriptorPool?] = []

    private var swapchain: VkSwapchainKHR?
    /// The swapchain images' size, in the display's natural orientation.
    private var extent = VkExtent2D()
    /// The window's size as the app sees it (rotated), which the draw list's device pixels use.
    private var logicalExtent = VkExtent2D()
    /// The rotation the swapchain's images are drawn with, so the compositor doesn't have to rotate them.
    private var preTransform = VK_SURFACE_TRANSFORM_IDENTITY_BIT_KHR
    private var swapchainImages: [VkImage?] = []
    private var imageViews: [VkImageView?] = []
    private var framebuffers: [VkFramebuffer?] = []
    /// One per swapchain image: signaled when the image's rendering is done, waited on by present.
    private var renderFinished: [VkSemaphore?] = []
    private var swapchainDirty = false

    private var frames: [FrameSlot] = []
    private var frameNumber = 0
    private var textures: [UInt64: GPUTexture] = [:]
    private var white: GPUTexture?
    /// Textures to destroy once the frame they were retired in is done.
    private var garbage: [(frame: Int, texture: GPUTexture)] = []
    private var reportedTextureError = false
    /// Set after a fatal error, or a frame that failed `maxFailedFrames` times running: the presenter is done.
    private var failed = false
    private static let maxFailedFrames = 3
    /// Fails frames as if the device were lost from this frame on, to test the fallback.
    private let failAfterFrames: Int?
    /// Makes every Nth `present` give up as if its waits had timed out, to test drawing the frame again.
    private let skipEvery: Int?
    private var presentCount = 0
    /// Longest wait for the GPU to finish an earlier frame or for the display to hand over an image (nanoseconds).
    /// Both happen on the main thread, where a wait without a limit would end in "isn't responding" if the GPU or
    /// SurfaceFlinger got stuck; giving up leaves the app handling events, and the frame is drawn at a later vsync.
    private static let waitLimit: UInt64 = 250_000_000
    /// Whether the last `present` gave up waiting: its frame wasn't drawn, but the presenter still works.
    public private(set) var skippedFrame = false
    private var debugMessenger: VkDebugUtilsMessengerEXT?

    /// Sets up Vulkan on `window`, or returns nil (and logs why) if any part of it fails.
    /// `failAfterFrames` makes every frame from that one on fail as a lost device would (for testing).
    public init?(window: OpaquePointer, failAfterFrames: Int? = nil, skipEvery: Int? = nil) {
        self.window = window
        self.failAfterFrames = failAfterFrames
        self.skipEvery = skipEvery
        ANativeWindow_acquire(window)
        do {
            try createInstance()
            try createSurface()
            try pickDevice()
            try createDevice()
            try createPipeline()
            try createFrames()
            white = try makeTexture(width: 1, height: 1)
            try recreateSwapchain()
        } catch {
            // Returning nil from here still runs deinit (self is fully initialized), which tears down what
            // was made and releases the window once.
            Self.log(6, "Vulkan unavailable, falling back to software: \(error)")
            return nil
        }
    }

    deinit {
        destroyAll()
        ANativeWindow_release(window)
    }

    /// The window's size changed: rebuild the swapchain before the next frame.
    public func surfaceChanged() { swapchainDirty = true }

    /// Draws a frame. Returns false once the presenter can't draw any more: after a fatal error (a lost
    /// device or surface, a swapchain that can't be rebuilt, or a failure once the frame's image was
    /// acquired) or when the frame fails a few times running. A failed frame is tried again at once, as no
    /// frame is drawn after it if the app is idle. The frame that returns false wasn't drawn, and the caller
    /// should replace the presenter.
    public func present(_ items: [DrawItem], clear: Color) -> Bool {
        skippedFrame = false
        guard !failed else { return false }
        presentCount += 1
        if let skipEvery, skipEvery > 1, presentCount % skipEvery == 0 {
            skip("simulated wait (debug.uikit.vulkan.skip_every)")
            return true
        }
        for attempt in 1...Self.maxFailedFrames {
            do {
                if let failAfterFrames, frameNumber >= failAfterFrames {
                    throw VulkanError("simulated device loss after \(failAfterFrames) frames (debug.uikit.vulkan.fail_after)",
                                      result: VK_ERROR_DEVICE_LOST)
                }
                try render(items, clear: clear)
                return true
            } catch let error as VulkanError {
                Self.log(6, "Vulkan frame failed (attempt \(attempt)): \(error)")
                if error.isFatal { break }
            } catch {
                Self.log(6, "Vulkan frame failed: \(error)")
                break
            }
        }
        failed = true
        return false
    }

    /// Leaves the frame undrawn, for the caller to ask for again.
    private func skip(_ reason: String) {
        skippedFrame = true
        Self.log(5, "Vulkan frame skipped: \(reason)")
    }

    // MARK: Setup

    private static let validationLayer = "VK_LAYER_KHRONOS_validation"
    private static let debugUtils = "VK_EXT_debug_utils"

    private func createInstance() throws {
        var app = VkApplicationInfo()
        app.sType = VK_STRUCTURE_TYPE_APPLICATION_INFO
        app.apiVersion = 1 << 22 // 1.0
        // The validation layer, when the APK has it, with its debug-utils extension for the messages.
        let validate = Self.instanceLayers().contains(Self.validationLayer)
            && Self.instanceExtensions(layer: Self.validationLayer).contains(Self.debugUtils)
        let layers = validate ? [Self.validationLayer] : []
        let extensions = ["VK_KHR_surface", "VK_KHR_android_surface"] + (validate ? [Self.debugUtils] : [])
        var messengerInfo = Self.messengerInfo()
        try withCStrings(extensions) { extensionNames in
            try withCStrings(layers) { layerNames in
                try withUnsafePointer(to: app) { appPtr in
                    try withUnsafePointer(to: &messengerInfo) { messengerPtr in
                        var info = VkInstanceCreateInfo()
                        info.sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO
                        // Also reports problems in vkCreateInstance and vkDestroyInstance themselves.
                        if validate { info.pNext = UnsafeRawPointer(messengerPtr) }
                        info.pApplicationInfo = appPtr
                        info.enabledExtensionCount = UInt32(extensions.count)
                        info.ppEnabledExtensionNames = extensionNames
                        info.enabledLayerCount = UInt32(layers.count)
                        info.ppEnabledLayerNames = layers.isEmpty ? nil : layerNames
                        try check(vkCreateInstance(&info, nil, &instance), "vkCreateInstance")
                    }
                }
            }
        }
        guard validate else { return }
        typealias Create = @convention(c) (VkInstance?, UnsafePointer<VkDebugUtilsMessengerCreateInfoEXT>?,
                                           UnsafePointer<VkAllocationCallbacks>?, UnsafeMutablePointer<VkDebugUtilsMessengerEXT?>?) -> VkResult
        if let create = vkGetInstanceProcAddr(instance, "vkCreateDebugUtilsMessengerEXT").map({ unsafeBitCast($0, to: Create.self) }) {
            try check(create(instance, &messengerInfo, nil, &debugMessenger), "vkCreateDebugUtilsMessengerEXT")
        }
        Self.log(4, "Vulkan validation enabled (\(Self.validationLayer))")
    }

    private static func instanceLayers() -> [String] {
        var count: UInt32 = 0
        guard vkEnumerateInstanceLayerProperties(&count, nil) == VK_SUCCESS, count > 0 else { return [] }
        var properties = [VkLayerProperties](repeating: VkLayerProperties(), count: Int(count))
        guard vkEnumerateInstanceLayerProperties(&count, &properties) == VK_SUCCESS else { return [] }
        return properties.prefix(Int(count)).map { p in
            withUnsafeBytes(of: p.layerName) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
        }
    }

    private static func instanceExtensions(layer: String) -> [String] {
        var count: UInt32 = 0
        guard vkEnumerateInstanceExtensionProperties(layer, &count, nil) == VK_SUCCESS, count > 0 else { return [] }
        var properties = [VkExtensionProperties](repeating: VkExtensionProperties(), count: Int(count))
        guard vkEnumerateInstanceExtensionProperties(layer, &count, &properties) == VK_SUCCESS else { return [] }
        return properties.prefix(Int(count)).map { p in
            withUnsafeBytes(of: p.extensionName) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
        }
    }

    /// Validation warnings and errors, of every type, to `validationMessage`.
    private static func messengerInfo() -> VkDebugUtilsMessengerCreateInfoEXT {
        var info = VkDebugUtilsMessengerCreateInfoEXT()
        info.sType = VK_STRUCTURE_TYPE_DEBUG_UTILS_MESSENGER_CREATE_INFO_EXT
        info.messageSeverity = VK_DEBUG_UTILS_MESSAGE_SEVERITY_WARNING_BIT_EXT.rawValue | VK_DEBUG_UTILS_MESSAGE_SEVERITY_ERROR_BIT_EXT.rawValue
        info.messageType = VK_DEBUG_UTILS_MESSAGE_TYPE_GENERAL_BIT_EXT.rawValue | VK_DEBUG_UTILS_MESSAGE_TYPE_VALIDATION_BIT_EXT.rawValue
            | VK_DEBUG_UTILS_MESSAGE_TYPE_PERFORMANCE_BIT_EXT.rawValue
        info.pfnUserCallback = validationMessage
        return info
    }

    private func createSurface() throws {
        var info = VkAndroidSurfaceCreateInfoKHR()
        info.sType = VK_STRUCTURE_TYPE_ANDROID_SURFACE_CREATE_INFO_KHR
        info.window = window
        try check(vkCreateAndroidSurfaceKHR(instance, &info, nil, &surface), "vkCreateAndroidSurfaceKHR")
    }

    private func pickDevice() throws {
        var count: UInt32 = 0
        try check(vkEnumeratePhysicalDevices(instance, &count, nil), "vkEnumeratePhysicalDevices")
        var devices = [VkPhysicalDevice?](repeating: nil, count: Int(count))
        try check(vkEnumeratePhysicalDevices(instance, &count, &devices), "vkEnumeratePhysicalDevices")
        for candidate in devices.prefix(Int(count)) {
            var familyCount: UInt32 = 0
            vkGetPhysicalDeviceQueueFamilyProperties(candidate, &familyCount, nil)
            var families = [VkQueueFamilyProperties](repeating: VkQueueFamilyProperties(), count: Int(familyCount))
            vkGetPhysicalDeviceQueueFamilyProperties(candidate, &familyCount, &families)
            for (i, family) in families.enumerated() where family.queueFlags & VK_QUEUE_GRAPHICS_BIT.rawValue != 0 {
                var supported: VkBool32 = 0
                vkGetPhysicalDeviceSurfaceSupportKHR(candidate, UInt32(i), surface, &supported)
                guard supported != 0 else { continue }
                physicalDevice = candidate
                queueFamily = UInt32(i)
                var properties = VkPhysicalDeviceProperties()
                vkGetPhysicalDeviceProperties(candidate, &properties)
                maxImageDimension = Int(properties.limits.maxImageDimension2D)
                let deviceName = withUnsafeBytes(of: properties.deviceName) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
                Self.log(4, "Vulkan device: \(deviceName)")
                vkGetPhysicalDeviceMemoryProperties(candidate, &memoryProperties)
                return
            }
        }
        throw VulkanError("no GPU with a graphics queue that can present to the window (\(count) devices)")
    }

    private func createDevice() throws {
        var priority: Float = 1
        try withCStrings(["VK_KHR_swapchain"]) { names in
            try withUnsafePointer(to: &priority) { priorityPtr in
                var queueInfo = VkDeviceQueueCreateInfo()
                queueInfo.sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO
                queueInfo.queueFamilyIndex = queueFamily
                queueInfo.queueCount = 1
                queueInfo.pQueuePriorities = priorityPtr
                try withUnsafePointer(to: queueInfo) { queuePtr in
                    var info = VkDeviceCreateInfo()
                    info.sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO
                    info.queueCreateInfoCount = 1
                    info.pQueueCreateInfos = queuePtr
                    info.enabledExtensionCount = 1
                    info.ppEnabledExtensionNames = names
                    try check(vkCreateDevice(physicalDevice, &info, nil, &device), "vkCreateDevice")
                }
            }
        }
        vkGetDeviceQueue(device, queueFamily, 0, &queue)

        var count: UInt32 = 0
        try check(vkGetPhysicalDeviceSurfaceFormatsKHR(physicalDevice, surface, &count, nil), "vkGetPhysicalDeviceSurfaceFormatsKHR")
        var formats = [VkSurfaceFormatKHR](repeating: VkSurfaceFormatKHR(), count: Int(count))
        try check(vkGetPhysicalDeviceSurfaceFormatsKHR(physicalDevice, surface, &count, &formats), "vkGetPhysicalDeviceSurfaceFormatsKHR")
        // Blending happens on the stored values, as SoftwareRenderer does, so take a UNORM format.
        guard let format = formats.first(where: { $0.format == VK_FORMAT_R8G8B8A8_UNORM })
            ?? formats.first(where: { $0.format == VK_FORMAT_B8G8R8A8_UNORM }) ?? formats.first else {
            throw VulkanError("the surface offers no formats")
        }
        surfaceFormat = format
        var properties = VkFormatProperties()
        vkGetPhysicalDeviceFormatProperties(physicalDevice, format.format, &properties)
        let needed = VK_FORMAT_FEATURE_COLOR_ATTACHMENT_BIT.rawValue | VK_FORMAT_FEATURE_COLOR_ATTACHMENT_BLEND_BIT.rawValue
            | VK_FORMAT_FEATURE_SAMPLED_IMAGE_BIT.rawValue | VK_FORMAT_FEATURE_SAMPLED_IMAGE_FILTER_LINEAR_BIT.rawValue
        groupsSupported = properties.optimalTilingFeatures & needed == needed
    }

    private func createPipeline() throws {
        // Render passes: clear, draw, present; and the ones that stop and resume at backdrops.
        renderPass = try makeRenderPass(load: false, from: VK_IMAGE_LAYOUT_UNDEFINED, to: VK_IMAGE_LAYOUT_PRESENT_SRC_KHR)
        renderPassClearToCopy = try makeRenderPass(load: false, from: VK_IMAGE_LAYOUT_UNDEFINED, to: VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL)
        renderPassLoadToCopy = try makeRenderPass(load: true, from: VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, to: VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL)
        renderPassLoadToPresent = try makeRenderPass(load: true, from: VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, to: VK_IMAGE_LAYOUT_PRESENT_SRC_KHR)
        renderPassOffscreen = try makeOffscreenRenderPass()
        try createPipelineObjects()
    }

    private func makeRenderPass(load: Bool, from initial: VkImageLayout, to final: VkImageLayout) throws -> VkRenderPass? {
        var pass: VkRenderPass?
        var attachment = VkAttachmentDescription()
        attachment.format = surfaceFormat.format
        attachment.samples = VK_SAMPLE_COUNT_1_BIT
        attachment.loadOp = load ? VK_ATTACHMENT_LOAD_OP_LOAD : VK_ATTACHMENT_LOAD_OP_CLEAR
        attachment.storeOp = VK_ATTACHMENT_STORE_OP_STORE
        attachment.stencilLoadOp = VK_ATTACHMENT_LOAD_OP_DONT_CARE
        attachment.stencilStoreOp = VK_ATTACHMENT_STORE_OP_DONT_CARE
        attachment.initialLayout = initial
        attachment.finalLayout = final
        var colorRef = VkAttachmentReference(attachment: 0, layout: VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL)
        var dependency = VkSubpassDependency()
        dependency.srcSubpass = UInt32.max // VK_SUBPASS_EXTERNAL
        dependency.dstSubpass = 0
        dependency.srcStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT.rawValue
        dependency.dstStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT.rawValue
        dependency.dstAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT.rawValue
        try withUnsafePointer(to: &colorRef) { colorRefPtr in
            var subpass = VkSubpassDescription()
            subpass.pipelineBindPoint = VK_PIPELINE_BIND_POINT_GRAPHICS
            subpass.colorAttachmentCount = 1
            subpass.pColorAttachments = colorRefPtr
            var info = VkRenderPassCreateInfo()
            info.sType = VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO
            info.attachmentCount = 1
            info.subpassCount = 1
            info.dependencyCount = 1
            try withUnsafePointer(to: &attachment) { info.pAttachments = $0
                try withUnsafePointer(to: &subpass) { info.pSubpasses = $0
                    try withUnsafePointer(to: &dependency) { info.pDependencies = $0
                        try check(vkCreateRenderPass(device, &info, nil, &pass), "vkCreateRenderPass")
                    }
                }
            }
        }
        return pass
    }

    private func createPipelineObjects() throws {
        // Samplers: bilinear and nearest, both clamped to the edge like Bitmap's sampling, and trilinear
        // over mip levels for the backdrop.
        linearSampler = try makeSampler(VK_FILTER_LINEAR)
        nearestSampler = try makeSampler(VK_FILTER_NEAREST)
        mipSampler = try makeSampler(VK_FILTER_LINEAR, mipmaps: true)

        // Set 0: the texture (binding 0) and the three samplers, fixed in the layout (binding 1).
        let samplers = [linearSampler, nearestSampler, mipSampler]
        try samplers.withUnsafeBufferPointer { samplerPtr in
            var bindings = [VkDescriptorSetLayoutBinding](repeating: VkDescriptorSetLayoutBinding(), count: 2)
            bindings[0].binding = 0
            bindings[0].descriptorType = VK_DESCRIPTOR_TYPE_SAMPLED_IMAGE
            bindings[0].descriptorCount = 1
            bindings[0].stageFlags = VK_SHADER_STAGE_FRAGMENT_BIT.rawValue
            bindings[1].binding = 1
            bindings[1].descriptorType = VK_DESCRIPTOR_TYPE_SAMPLER
            bindings[1].descriptorCount = 3
            bindings[1].stageFlags = VK_SHADER_STAGE_FRAGMENT_BIT.rawValue
            bindings[1].pImmutableSamplers = samplerPtr.baseAddress
            try bindings.withUnsafeBufferPointer { bindingPtr in
                var info = VkDescriptorSetLayoutCreateInfo()
                info.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO
                info.bindingCount = 2
                info.pBindings = bindingPtr.baseAddress
                try check(vkCreateDescriptorSetLayout(device, &info, nil, &setLayout), "vkCreateDescriptorSetLayout")
            }
        }

        var pushRange = VkPushConstantRange(stageFlags: Self.pushStages, offset: 0, size: UInt32(Self.pushFloats * 4))
        try withUnsafePointer(to: &setLayout) { layoutPtr in
            try withUnsafePointer(to: &pushRange) { rangePtr in
                var info = VkPipelineLayoutCreateInfo()
                info.sType = VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO
                info.setLayoutCount = 1
                info.pSetLayouts = layoutPtr
                info.pushConstantRangeCount = 1
                info.pPushConstantRanges = rangePtr
                try check(vkCreatePipelineLayout(device, &info, nil, &pipelineLayout), "vkCreatePipelineLayout")
            }
        }

        let vertexModule = try makeShaderModule(quadVertSPIRV)
        defer { vkDestroyShaderModule(device, vertexModule, nil) }
        let fragmentModule = try makeShaderModule(quadFragSPIRV)
        defer { vkDestroyShaderModule(device, fragmentModule, nil) }

        try withCStrings(["main"]) { entry in
            var stages = [VkPipelineShaderStageCreateInfo](repeating: VkPipelineShaderStageCreateInfo(), count: 2)
            for i in 0..<2 {
                stages[i].sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO
                stages[i].pName = entry[0]
            }
            stages[0].stage = VK_SHADER_STAGE_VERTEX_BIT
            stages[0].module = vertexModule
            stages[1].stage = VK_SHADER_STAGE_FRAGMENT_BIT
            stages[1].module = fragmentModule

            // One binding, advanced per instance: the DrawItem as 12 vec4s (see quad.vert).
            var binding = VkVertexInputBindingDescription(binding: 0, stride: UInt32(Self.instanceFloats * 4),
                                                          inputRate: VK_VERTEX_INPUT_RATE_INSTANCE)
            let attributes = (0..<12).map {
                VkVertexInputAttributeDescription(location: UInt32($0), binding: 0, format: VK_FORMAT_R32G32B32A32_SFLOAT,
                                                  offset: UInt32($0 * 16))
            }
            var inputAssembly = VkPipelineInputAssemblyStateCreateInfo()
            inputAssembly.sType = VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO
            inputAssembly.topology = VK_PRIMITIVE_TOPOLOGY_TRIANGLE_STRIP
            var viewportState = VkPipelineViewportStateCreateInfo()
            viewportState.sType = VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO
            viewportState.viewportCount = 1
            viewportState.scissorCount = 1
            var raster = VkPipelineRasterizationStateCreateInfo()
            raster.sType = VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO
            raster.polygonMode = VK_POLYGON_MODE_FILL
            raster.cullMode = VK_CULL_MODE_NONE.rawValue
            raster.frontFace = VK_FRONT_FACE_COUNTER_CLOCKWISE
            raster.lineWidth = 1
            var multisample = VkPipelineMultisampleStateCreateInfo()
            multisample.sType = VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO
            multisample.rasterizationSamples = VK_SAMPLE_COUNT_1_BIT
            // Premultiplied source over.
            var blendAttachment = VkPipelineColorBlendAttachmentState()
            blendAttachment.blendEnable = 1
            blendAttachment.srcColorBlendFactor = VK_BLEND_FACTOR_ONE
            blendAttachment.dstColorBlendFactor = VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA
            blendAttachment.colorBlendOp = VK_BLEND_OP_ADD
            blendAttachment.srcAlphaBlendFactor = VK_BLEND_FACTOR_ONE
            blendAttachment.dstAlphaBlendFactor = VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA
            blendAttachment.alphaBlendOp = VK_BLEND_OP_ADD
            blendAttachment.colorWriteMask = 0xF
            let dynamicStates = [VK_DYNAMIC_STATE_VIEWPORT, VK_DYNAMIC_STATE_SCISSOR]

            try withUnsafePointer(to: &binding) { bindingPtr in
            try attributes.withUnsafeBufferPointer { attributePtr in
            try withUnsafePointer(to: &blendAttachment) { blendPtr in
            try dynamicStates.withUnsafeBufferPointer { dynamicPtr in
                var vertexInput = VkPipelineVertexInputStateCreateInfo()
                vertexInput.sType = VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO
                vertexInput.vertexBindingDescriptionCount = 1
                vertexInput.pVertexBindingDescriptions = bindingPtr
                vertexInput.vertexAttributeDescriptionCount = UInt32(attributes.count)
                vertexInput.pVertexAttributeDescriptions = attributePtr.baseAddress
                var blend = VkPipelineColorBlendStateCreateInfo()
                blend.sType = VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO
                blend.attachmentCount = 1
                blend.pAttachments = blendPtr
                var dynamic = VkPipelineDynamicStateCreateInfo()
                dynamic.sType = VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO
                dynamic.dynamicStateCount = UInt32(dynamicStates.count)
                dynamic.pDynamicStates = dynamicPtr.baseAddress
                try stages.withUnsafeBufferPointer { stagePtr in
                try withUnsafePointer(to: &vertexInput) { vertexInputPtr in
                try withUnsafePointer(to: &inputAssembly) { inputAssemblyPtr in
                try withUnsafePointer(to: &viewportState) { viewportPtr in
                try withUnsafePointer(to: &raster) { rasterPtr in
                try withUnsafePointer(to: &multisample) { multisamplePtr in
                try withUnsafePointer(to: &blend) { blendStatePtr in
                try withUnsafePointer(to: &dynamic) { dynamicStatePtr in
                    var info = VkGraphicsPipelineCreateInfo()
                    info.sType = VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO
                    info.stageCount = 2
                    info.pStages = stagePtr.baseAddress
                    info.pVertexInputState = vertexInputPtr
                    info.pInputAssemblyState = inputAssemblyPtr
                    info.pViewportState = viewportPtr
                    info.pRasterizationState = rasterPtr
                    info.pMultisampleState = multisamplePtr
                    info.pColorBlendState = blendStatePtr
                    info.pDynamicState = dynamicStatePtr
                    info.layout = pipelineLayout
                    info.renderPass = renderPass
                    info.subpass = 0
                    try check(vkCreateGraphicsPipelines(device, nil, 1, &info, nil, &pipeline), "vkCreateGraphicsPipelines")
                }}}}}}}}
            }}}}
        }
    }

    private func makeSampler(_ filter: VkFilter, mipmaps: Bool = false) throws -> VkSampler? {
        var info = VkSamplerCreateInfo()
        info.sType = VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO
        info.magFilter = filter
        info.minFilter = filter
        info.mipmapMode = mipmaps ? VK_SAMPLER_MIPMAP_MODE_LINEAR : VK_SAMPLER_MIPMAP_MODE_NEAREST
        info.addressModeU = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE
        info.addressModeV = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE
        info.addressModeW = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE
        info.maxLod = mipmaps ? 16 : 0
        var sampler: VkSampler?
        try check(vkCreateSampler(device, &info, nil, &sampler), "vkCreateSampler")
        return sampler
    }

    private func makeShaderModule(_ code: [UInt32]) throws -> VkShaderModule? {
        var module: VkShaderModule?
        try code.withUnsafeBufferPointer { codePtr in
            var info = VkShaderModuleCreateInfo()
            info.sType = VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO
            info.codeSize = code.count * 4
            info.pCode = codePtr.baseAddress
            try check(vkCreateShaderModule(device, &info, nil, &module), "vkCreateShaderModule")
        }
        return module
    }

    private func createFrames() throws {
        for _ in 0..<Self.framesInFlight {
            let frame = FrameSlot()
            var poolInfo = VkCommandPoolCreateInfo()
            poolInfo.sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO
            poolInfo.flags = VK_COMMAND_POOL_CREATE_TRANSIENT_BIT.rawValue
            poolInfo.queueFamilyIndex = queueFamily
            try check(vkCreateCommandPool(device, &poolInfo, nil, &frame.commandPool), "vkCreateCommandPool")
            var allocInfo = VkCommandBufferAllocateInfo()
            allocInfo.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO
            allocInfo.commandPool = frame.commandPool
            allocInfo.level = VK_COMMAND_BUFFER_LEVEL_PRIMARY
            allocInfo.commandBufferCount = 1
            try check(vkAllocateCommandBuffers(device, &allocInfo, &frame.commandBuffer), "vkAllocateCommandBuffers")
            var fenceInfo = VkFenceCreateInfo()
            fenceInfo.sType = VK_STRUCTURE_TYPE_FENCE_CREATE_INFO
            fenceInfo.flags = VK_FENCE_CREATE_SIGNALED_BIT.rawValue
            try check(vkCreateFence(device, &fenceInfo, nil, &frame.fence), "vkCreateFence")
            frame.imageAcquired = try makeSemaphore()
            frames.append(frame)
        }
    }

    private func makeSemaphore() throws -> VkSemaphore? {
        var info = VkSemaphoreCreateInfo()
        info.sType = VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO
        var semaphore: VkSemaphore?
        try check(vkCreateSemaphore(device, &info, nil, &semaphore), "vkCreateSemaphore")
        return semaphore
    }

    // MARK: Swapchain

    /// `recreateSwapchain` mid-run, where failing to rebuild the swapchain ends the presenter.
    private func rebuildSwapchain() throws {
        do {
            try recreateSwapchain()
        } catch let error as VulkanError {
            throw VulkanError("rebuilding the swapchain: \(error)", result: error.result, fatal: true)
        }
    }

    /// Whether the GPU finished the frames it was given, waiting at most `waitLimit`. Rebuilding the swapchain ends in
    /// `vkDeviceWaitIdle`, which has no limit, so a stuck GPU has to be noticed before it.
    private func framesFinished() throws -> Bool {
        let fences = frames.map(\.fence)
        let waited = vkWaitForFences(device, UInt32(fences.count), fences, 1, Self.waitLimit)
        if waited == VK_TIMEOUT { return false }
        try check(waited, "vkWaitForFences")
        return true
    }

    private func recreateSwapchain() throws {
        swapchainDirty = false
        let width = UInt32(max(0, ANativeWindow_getWidth(window))), height = UInt32(max(0, ANativeWindow_getHeight(window)))
        if swapchain != nil { vkDeviceWaitIdle(device) }
        destroySwapchainResources()
        for frame in frames {
            if let backdrop = frame.backdrop { destroy(backdrop) }
            frame.backdrop = nil
        }
        guard width > 0, height > 0 else {
            destroySwapchain()
            return
        }

        var caps = VkSurfaceCapabilitiesKHR()
        try check(vkGetPhysicalDeviceSurfaceCapabilitiesKHR(physicalDevice, surface, &caps), "vkGetPhysicalDeviceSurfaceCapabilitiesKHR")
        // Pre-rotate: draw in the display's orientation (the current transform), as Android recommends, so
        // the compositor needn't rotate each frame. Mirrored transforms fall back to drawing upright.
        let transform = Self.rotation(of: caps.currentTransform) != nil ? caps.currentTransform : VK_SURFACE_TRANSFORM_IDENTITY_BIT_KHR
        let quarterTurn = transform == VK_SURFACE_TRANSFORM_ROTATE_90_BIT_KHR || transform == VK_SURFACE_TRANSFORM_ROTATE_270_BIT_KHR
        let alphaModes: [VkCompositeAlphaFlagBitsKHR] = [VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR, VK_COMPOSITE_ALPHA_INHERIT_BIT_KHR,
                                                         VK_COMPOSITE_ALPHA_PRE_MULTIPLIED_BIT_KHR, VK_COMPOSITE_ALPHA_POST_MULTIPLIED_BIT_KHR]
        let alpha = alphaModes.first { caps.supportedCompositeAlpha & $0.rawValue != 0 } ?? VK_COMPOSITE_ALPHA_INHERIT_BIT_KHR
        var imageCount = max(caps.minImageCount, 2)
        if caps.maxImageCount > 0 { imageCount = min(imageCount, caps.maxImageCount) }

        var info = VkSwapchainCreateInfoKHR()
        info.sType = VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR
        info.surface = surface
        info.minImageCount = imageCount
        info.imageFormat = surfaceFormat.format
        info.imageColorSpace = surfaceFormat.colorSpace
        info.imageExtent = quarterTurn ? VkExtent2D(width: height, height: width) : VkExtent2D(width: width, height: height)
        info.imageArrayLayers = 1
        // Backdrops copy from the image: that needs it as a transfer source and blits between the formats.
        backdropSupported = caps.supportedUsageFlags & VK_IMAGE_USAGE_TRANSFER_SRC_BIT.rawValue != 0 && Self.canBlit(physicalDevice, surfaceFormat.format)
        info.imageUsage = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT.rawValue | (backdropSupported ? VK_IMAGE_USAGE_TRANSFER_SRC_BIT.rawValue : 0)
        info.imageSharingMode = VK_SHARING_MODE_EXCLUSIVE
        info.preTransform = transform
        info.compositeAlpha = alpha
        info.presentMode = VK_PRESENT_MODE_FIFO_KHR
        info.clipped = 1
        info.oldSwapchain = swapchain
        var newSwapchain: VkSwapchainKHR?
        let result = vkCreateSwapchainKHR(device, &info, nil, &newSwapchain)
        destroySwapchain()
        try check(result, "vkCreateSwapchainKHR")
        swapchain = newSwapchain
        extent = info.imageExtent
        logicalExtent = VkExtent2D(width: width, height: height)
        preTransform = transform

        var count: UInt32 = 0
        try check(vkGetSwapchainImagesKHR(device, swapchain, &count, nil), "vkGetSwapchainImagesKHR")
        swapchainImages = [VkImage?](repeating: nil, count: Int(count))
        try check(vkGetSwapchainImagesKHR(device, swapchain, &count, &swapchainImages), "vkGetSwapchainImagesKHR")
        for image in swapchainImages {
            let view = try makeImageView(image, format: surfaceFormat.format)
            imageViews.append(view)
            var framebuffer: VkFramebuffer?
            try withUnsafePointer(to: view) { viewPtr in
                var fbInfo = VkFramebufferCreateInfo()
                fbInfo.sType = VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO
                fbInfo.renderPass = renderPass
                fbInfo.attachmentCount = 1
                fbInfo.pAttachments = viewPtr
                fbInfo.width = extent.width
                fbInfo.height = extent.height
                fbInfo.layers = 1
                try check(vkCreateFramebuffer(device, &fbInfo, nil, &framebuffer), "vkCreateFramebuffer")
            }
            framebuffers.append(framebuffer)
            renderFinished.append(try makeSemaphore())
        }
    }

    /// Quarter turns for the rotations (in degrees, clockwise), nil for the mirrored transforms.
    private static func rotation(of transform: VkSurfaceTransformFlagBitsKHR) -> Int? {
        switch transform {
        case VK_SURFACE_TRANSFORM_IDENTITY_BIT_KHR: return 0
        case VK_SURFACE_TRANSFORM_ROTATE_90_BIT_KHR: return 90
        case VK_SURFACE_TRANSFORM_ROTATE_180_BIT_KHR: return 180
        case VK_SURFACE_TRANSFORM_ROTATE_270_BIT_KHR: return 270
        default: return nil
        }
    }

    private static func cosine(_ degrees: Int) -> Float { [1, 0, -1, 0][(degrees / 90) % 4] }
    private static func sine(_ degrees: Int) -> Float { [0, 1, 0, -1][(degrees / 90) % 4] }

    private func currentTransform() -> VkSurfaceTransformFlagBitsKHR {
        var caps = VkSurfaceCapabilitiesKHR()
        guard vkGetPhysicalDeviceSurfaceCapabilitiesKHR(physicalDevice, surface, &caps) == VK_SUCCESS else { return preTransform }
        return caps.currentTransform
    }

    private func destroySwapchainResources() {
        for framebuffer in framebuffers { vkDestroyFramebuffer(device, framebuffer, nil) }
        for view in imageViews { vkDestroyImageView(device, view, nil) }
        for semaphore in renderFinished { vkDestroySemaphore(device, semaphore, nil) }
        framebuffers = []
        imageViews = []
        renderFinished = []
        swapchainImages = []
    }

    private func destroySwapchain() {
        if let swapchain { vkDestroySwapchainKHR(device, swapchain, nil) }
        swapchain = nil
    }

    private func makeImageView(_ image: VkImage?, format: VkFormat) throws -> VkImageView? {
        var info = VkImageViewCreateInfo()
        info.sType = VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO
        info.image = image
        info.viewType = VK_IMAGE_VIEW_TYPE_2D
        info.format = format
        info.subresourceRange = Self.colorRange
        var view: VkImageView?
        try check(vkCreateImageView(device, &info, nil, &view), "vkCreateImageView")
        return view
    }

    private static let colorRange = VkImageSubresourceRange(aspectMask: VK_IMAGE_ASPECT_COLOR_BIT.rawValue, baseMipLevel: 0,
                                                             levelCount: 1, baseArrayLayer: 0, layerCount: 1)

    // MARK: Frames

    private struct Upload {
        var texture: GPUTexture
        var bitmap: Bitmap
        var fresh: Bool
    }

    private func render(_ items: [DrawItem], clear: Color) throws {
        let width = UInt32(max(0, ANativeWindow_getWidth(window))), height = UInt32(max(0, ANativeWindow_getHeight(window)))
        if swapchain == nil || swapchainDirty || width != logicalExtent.width || height != logicalExtent.height {
            guard try framesFinished() else { return skip("the GPU is still drawing, so the swapchain can't be rebuilt") }
            try rebuildSwapchain()
        }
        guard swapchain != nil else { return }

        let frame = frames[frameNumber % Self.framesInFlight]
        let waited = vkWaitForFences(device, 1, &frame.fence, 1, Self.waitLimit)
        if waited == VK_TIMEOUT { return skip("the GPU is still drawing an earlier one") }
        try check(waited, "vkWaitForFences")
        collectGarbage()

        // Instance data, texture uploads and the draws, batched by texture. Done before acquiring an image,
        // so a failure here can't leave an image acquired and never presented (which would block later
        // acquires) or the slot's semaphore signaled with no wait.
        var uploads: [Upload] = []
        var submitted = false
        defer {
            // Uploads that never reached the GPU: make the next frame upload them again.
            if !submitted { for upload in uploads { upload.texture.version = Int.min } }
        }
        if let white, white.version != 1 {
            white.version = 1
            uploads.append(Upload(texture: white, bitmap: Bitmap(width: 1, height: 1, pixels: [255, 255, 255, 255]), fresh: true))
        }
        let capacity = Self.instanceCount(items)
        try frame.instances.reserve(capacity * Self.instanceFloats * 4, usage: VK_BUFFER_USAGE_VERTEX_BUFFER_BIT, presenter: self)
        let data = frame.instances.mapped!.assumingMemoryBound(to: Float.self)
        var count = 0
        let noClip = Clip(rect: SIMD4(-1e6, -1e6, 1e6, 1e6))
        // Groups (filtered or isolated layers) are drawn into offscreen targets first, inner groups before the
        // groups they're in, in these passes; the frame's draws then sample the targets.
        var passes: [OffscreenPass] = []
        var fallbackTextures: UInt64 = 0
        beginTargets(frame)

        func put(transform: Matrix4, rect: SIMD4<Float>, radii: SIMD4<Float>, color c: Color, clip: Clip, params: SIMD4<Float>,
                 uv: SIMD4<Float>, kind: SIMD4<Float>) {
            let p = data + count * Self.instanceFloats
            for i in 0..<16 { p[i] = transform.m[i] }
            store(rect, p + 16)
            store(radii, p + 20)
            store(SIMD4(c.r, c.g, c.b, c.a), p + 24)
            store(clip.rect, p + 28)
            store(params, p + 32)
            store(uv, p + 36)
            store(kind, p + 40)
            store(clip.radii, p + 44)
            count += 1
        }

        /// A quad over `width` by `height` pixels of a target that samples `source`'s same-sized corner.
        func putPass(kind: Float, width: Int, height: Int, source: OffscreenTarget, uvScale: Float = 1, sigma: Float = 0,
                     opaque: Bool = false, step: SIMD2<Float> = .zero) {
            let uv = SIMD4(0, 0, Float(width) * uvScale / Float(source.width), Float(height) * uvScale / Float(source.height))
            put(transform: .identity, rect: SIMD4(0, 0, Float(width), Float(height)), radii: .zero, color: .white, clip: noClip,
                params: SIMD4(0, sigma, opaque ? 1 : 0, 1), uv: uv, kind: SIMD4(kind, kind == 1 ? 0 : 1, step.x, step.y))
        }

        /// The draws for `list`, batched by texture. `finals` gets the targets of the groups in it, which its draws read.
        func encode(_ list: [DrawItem], onScreen: Bool, finals: inout [OffscreenTarget]) throws -> [Draw] {
            var draws: [Draw] = []
            var currentSet = white?.descriptorSet
            var needsNewDraw = true
            for item in list {
                guard count < capacity, item.transform.inverseAffine2D() != nil else { continue }
                let clip = item.clip ?? noClip
                guard !clip.isEmpty else { continue }
                var kind: Float = 0, nearest: Float = 0, sigma: Float = 0
                var uv = SIMD4<Float>(0, 0, 1, 1)
                var c = item.color
                var isBackdrop = false
                switch item.fill {
                case .color: break
                case .shadow(let s): kind = 2; sigma = s
                case .backdrop(let s, let saturation):
                    if backdropSupported && onScreen {
                        // Sigma in the image's pixels; the image's size and the saturation ride in the uv slot.
                        kind = 3
                        sigma = s * item.transform.approximateScale
                        uv = SIMD4(Float(extent.width), Float(extent.height), saturation, 0)
                        isBackdrop = true
                    } else {
                        // No copies of the frame (or inside a group): a frosted tint stands in for the blur.
                        let a = item.color.a * 0.75
                        c = Color(r: 0.92 * a, g: 0.92 * a, b: 0.94 * a, a: a)
                    }
                case .texture(let t, let u):
                    let gpu: GPUTexture?
                    do {
                        gpu = try texture(for: t, uploads: &uploads)
                    } catch {
                        // Skip just this item: failing the frame would fail every frame that shows the texture.
                        if !reportedTextureError { Self.log(6, "Vulkan texture \(t.bitmap.width)x\(t.bitmap.height) failed: \(error)") }
                        reportedTextureError = true
                        continue
                    }
                    guard let gpu else { continue }
                    kind = 1; uv = u; nearest = t.nearest ? 1 : 0
                    if gpu.descriptorSet != currentSet {
                        currentSet = gpu.descriptorSet
                        needsNewDraw = true
                    }
                case .group(let group):
                    guard let result = try encodeGroup(group) else { continue }
                    if let target = result.target { finals.append(target) }
                    kind = 1; uv = result.uv; nearest = result.nearest
                    // The group's own instances went in after this list's last batch.
                    currentSet = result.set
                    needsNewDraw = true
                }
                guard count < capacity else { continue }
                if isBackdrop {
                    // A draw of its own, after the frame so far is copied.
                    draws.append(Draw(set: nil, first: UInt32(count), count: 0, backdrop: true))
                    needsNewDraw = true
                } else if needsNewDraw {
                    draws.append(Draw(set: currentSet, first: UInt32(count), count: 0, backdrop: false))
                    needsNewDraw = false
                }
                // A shadow's knockout: a flag, and the offset back to the shape that casts it.
                let knockout = kind == 2 ? item.knockout : nil
                put(transform: item.transform, rect: item.rect, radii: item.radii, color: c, clip: clip,
                    params: SIMD4(item.borderWidth, sigma, knockout == nil ? 0 : 1, item.transform.approximateScale),
                    uv: uv, kind: SIMD4(kind, nearest, knockout?.x ?? 0, knockout?.y ?? 0))
                draws[draws.count - 1].count += 1
            }
            return draws
        }

        /// Draws `group` into a target and runs its filters, in passes; the result's descriptor set and the part of
        /// it to sample. Without offscreen targets, the CPU draws the group and it's uploaded as a texture.
        func encodeGroup(_ group: DrawGroup) throws -> GroupResult? {
            if groupsSupported, group.width <= maxImageDimension, group.height <= maxImageDimension {
                let content = try acquireTarget(frame, width: group.width, height: group.height)
                var inner: [OffscreenTarget] = []
                let draws = try encode(group.items, onScreen: false, finals: &inner)
                passes.append(OffscreenPass(target: content, draws: draws, matrix: nil))
                // Later passes may draw into the inner groups' targets again once this pass has read them.
                for target in inner { target.inUse = false }
                var current = content, factor = 1
                var width = group.width, height = group.height
                func pass(_ kind: Float, into target: OffscreenTarget, matrix: ColorMatrix? = nil, uvScale: Float = 1,
                          sigma: Float = 0, opaque: Bool = false, step: SIMD2<Float> = .zero) {
                    guard count < capacity else { return }
                    let first = UInt32(count)
                    putPass(kind: kind, width: width, height: height, source: current,
                            uvScale: uvScale, sigma: sigma, opaque: opaque, step: step)
                    passes.append(OffscreenPass(target: target, draws: [Draw(set: current.texture.descriptorSet, first: first, count: 1, backdrop: false)],
                                                matrix: matrix))
                    current.inUse = false
                    current = target
                }
                for filter in group.filters {
                    switch filter {
                    case .colorMatrix(let matrix):
                        pass(4, into: try acquireTarget(frame, width: width, height: height), matrix: matrix)
                    case let .blur(sigma, opaque):
                        // Wide blurs run on a copy halved as many times as GroupFilters' factor says.
                        let wanted = GroupFilters.blurFactor(sigma: sigma)
                        while factor < wanted {
                            width = (width + 1) / 2
                            height = (height + 1) / 2
                            factor *= 2
                            pass(1, into: try acquireTarget(frame, width: width, height: height), uvScale: 2)
                        }
                        // (An opaque blur of nothing still comes out opaque.)
                        let s = max(sigma / Float(factor), 0.01)
                        pass(5, into: try acquireTarget(frame, width: width, height: height), sigma: s,
                             step: SIMD2(1 / Float(current.width), 0))
                        pass(5, into: try acquireTarget(frame, width: width, height: height), sigma: s, opaque: opaque,
                             step: SIMD2(0, 1 / Float(current.height)))
                    }
                }
                current.inUse = true
                let uv = SIMD4(0, 0, Float(group.width) / Float(factor) / Float(current.width),
                               Float(group.height) / Float(factor) / Float(current.height))
                return GroupResult(set: current.texture.descriptorSet, target: current, uv: uv, nearest: factor == 1 ? 1 : 0)
            }
            var image = Bitmap(width: group.width, height: group.height)
            SoftwareRenderer().render(group.items, into: &image)
            for filter in group.filters { GroupFilters.apply(filter, to: &image) }
            fallbackTextures += 1
            let texture = Texture(id: UInt64.max - fallbackTextures, version: frameNumber, bitmap: image, nearest: true)
            guard let gpu = try? self.texture(for: texture, uploads: &uploads) else { return nil }
            return GroupResult(set: gpu.descriptorSet, target: nil, uv: SIMD4(0, 0, 1, 1), nearest: 1)
        }

        var onScreenFinals: [OffscreenTarget] = []
        let draws = try encode(items, onScreen: true, finals: &onScreenFinals)
        let staging = uploads.reduce(0) { $0 + $1.bitmap.pixels.count }
        if staging > 0 { try frame.staging.reserve(staging, usage: VK_BUFFER_USAGE_TRANSFER_SRC_BIT, presenter: self) }
        let lastBackdrop = draws.lastIndex { $0.backdrop && $0.count > 0 }
        if lastBackdrop != nil { try prepareBackdrop(frame) }

        var imageIndex: UInt32 = 0
        var result = vkAcquireNextImageKHR(device, swapchain, Self.waitLimit, frame.imageAcquired, nil, &imageIndex)
        if result == VK_ERROR_OUT_OF_DATE_KHR {
            guard try framesFinished() else {
                swapchainDirty = true
                return skip("the GPU is still drawing, so the swapchain can't be rebuilt")
            }
            try rebuildSwapchain()
            guard swapchain != nil else { return }
            // The rebuild dropped the frame's backdrop texture with the old image's size.
            if lastBackdrop != nil { try prepareBackdrop(frame) }
            result = vkAcquireNextImageKHR(device, swapchain, Self.waitLimit, frame.imageAcquired, nil, &imageIndex)
        }
        if result == VK_TIMEOUT || result == VK_NOT_READY { return skip("the display has no free image") }
        // Android reports SUBOPTIMAL when the display's rotation no longer matches the swapchain's (e.g. after
        // a half turn, which keeps the window's size): draw this frame, and rebuild for the next.
        if result == VK_SUBOPTIMAL_KHR {
            if currentTransform() != preTransform { swapchainDirty = true }
        } else {
            if result == VK_ERROR_OUT_OF_DATE_KHR { swapchainDirty = true }
            try check(result, "vkAcquireNextImageKHR")
        }

        let cmd = frame.commandBuffer
        try checkAcquired(vkResetCommandPool(device, frame.commandPool, 0), "vkResetCommandPool")
        var begin = VkCommandBufferBeginInfo()
        begin.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO
        begin.flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT.rawValue
        try checkAcquired(vkBeginCommandBuffer(cmd, &begin), "vkBeginCommandBuffer")
        if !uploads.isEmpty { recordUploads(uploads, staging: frame.staging, cmd: cmd) }
        for pass in passes { recordOffscreen(pass, cmd: cmd, frame: frame) }

        var clearValue = VkClearValue(color: VkClearColorValue(float32: (clear.r, clear.g, clear.b, clear.a)))
        withUnsafePointer(to: &clearValue) { clearPtr in
            var pass = VkRenderPassBeginInfo()
            pass.sType = VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO
            pass.renderPass = lastBackdrop != nil ? renderPassClearToCopy : renderPass
            pass.framebuffer = framebuffers[Int(imageIndex)]
            pass.renderArea = VkRect2D(offset: VkOffset2D(x: 0, y: 0), extent: extent)
            pass.clearValueCount = 1
            pass.pClearValues = clearPtr
            vkCmdBeginRenderPass(cmd, &pass, VK_SUBPASS_CONTENTS_INLINE)
        }
        if count > 0 {
            func bindState() {
                vkCmdBindPipeline(cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, pipeline)
                var viewport = VkViewport(x: 0, y: 0, width: Float(extent.width), height: Float(extent.height), minDepth: 0, maxDepth: 1)
                vkCmdSetViewport(cmd, 0, 1, &viewport)
                var scissor = VkRect2D(offset: VkOffset2D(x: 0, y: 0), extent: extent)
                vkCmdSetScissor(cmd, 0, 1, &scissor)
                // The draw list's pixel size, and the rotation from its upright clip space to the images'.
                let angle = Self.rotation(of: preTransform) ?? 0
                var push = Self.pushConstants(viewport: SIMD2(Float(logicalExtent.width), Float(logicalExtent.height)),
                                              rotation: SIMD2(Self.cosine(angle), Self.sine(angle)), matrix: nil)
                vkCmdPushConstants(cmd, pipelineLayout, Self.pushStages, 0, UInt32(push.count * 4), &push)
                var buffer = frame.instances.buffer
                var offset: VkDeviceSize = 0
                vkCmdBindVertexBuffers(cmd, 0, 1, &buffer, &offset)
            }
            bindState()
            var bound: VkDescriptorSet?
            for (index, draw) in draws.enumerated() where draw.count > 0 {
                if draw.backdrop, let backdrop = frame.backdrop {
                    // Copy what's drawn so far, then go on drawing on top of it, starting with the backdrop.
                    vkCmdEndRenderPass(cmd)
                    recordBackdropCopy(cmd, image: swapchainImages[Int(imageIndex)], frame: frame)
                    var pass = VkRenderPassBeginInfo()
                    pass.sType = VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO
                    pass.renderPass = index == lastBackdrop ? renderPassLoadToPresent : renderPassLoadToCopy
                    pass.framebuffer = framebuffers[Int(imageIndex)]
                    pass.renderArea = VkRect2D(offset: VkOffset2D(x: 0, y: 0), extent: extent)
                    vkCmdBeginRenderPass(cmd, &pass, VK_SUBPASS_CONTENTS_INLINE)
                    bindState()
                    var set = backdrop.descriptorSet
                    vkCmdBindDescriptorSets(cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, pipelineLayout, 0, 1, &set, 0, nil)
                    bound = backdrop.descriptorSet
                    vkCmdDraw(cmd, 4, draw.count, 0, draw.first)
                    continue
                }
                if draw.set != bound {
                    var set = draw.set
                    vkCmdBindDescriptorSets(cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, pipelineLayout, 0, 1, &set, 0, nil)
                    bound = draw.set
                }
                vkCmdDraw(cmd, 4, draw.count, 0, draw.first)
            }
        }
        vkCmdEndRenderPass(cmd)
        try checkAcquired(vkEndCommandBuffer(cmd), "vkEndCommandBuffer")

        try checkAcquired(vkResetFences(device, 1, &frame.fence), "vkResetFences")
        var waitStage = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT.rawValue
        var commandBuffer = cmd
        var waitSemaphore = frame.imageAcquired
        var signalSemaphore = renderFinished[Int(imageIndex)]
        var submit = VkSubmitInfo()
        submit.sType = VK_STRUCTURE_TYPE_SUBMIT_INFO
        submit.waitSemaphoreCount = 1
        submit.signalSemaphoreCount = 1
        submit.commandBufferCount = 1
        let submitResult = withUnsafePointer(to: &waitSemaphore) { waitPtr in
            withUnsafePointer(to: &waitStage) { stagePtr in
                withUnsafePointer(to: &commandBuffer) { cmdPtr in
                    withUnsafePointer(to: &signalSemaphore) { signalPtr in
                        submit.pWaitSemaphores = waitPtr
                        submit.pWaitDstStageMask = stagePtr
                        submit.pCommandBuffers = cmdPtr
                        submit.pSignalSemaphores = signalPtr
                        return vkQueueSubmit(queue, 1, &submit, frame.fence)
                    }
                }
            }
        }
        try checkAcquired(submitResult, "vkQueueSubmit")
        submitted = true

        var presentSwapchain = swapchain
        var present = VkPresentInfoKHR()
        present.sType = VK_STRUCTURE_TYPE_PRESENT_INFO_KHR
        present.waitSemaphoreCount = 1
        present.swapchainCount = 1
        let presented = withUnsafePointer(to: &signalSemaphore) { signalPtr in
            withUnsafePointer(to: &presentSwapchain) { swapchainPtr in
                withUnsafePointer(to: &imageIndex) { indexPtr in
                    present.pWaitSemaphores = signalPtr
                    present.pSwapchains = swapchainPtr
                    present.pImageIndices = indexPtr
                    return vkQueuePresentKHR(queue, &present)
                }
            }
        }
        if presented == VK_ERROR_OUT_OF_DATE_KHR {
            swapchainDirty = true
        } else if presented == VK_SUBOPTIMAL_KHR {
            if currentTransform() != preTransform { swapchainDirty = true }
        } else {
            try checkAcquired(presented, "vkQueuePresentKHR")
        }

        frameNumber += 1
        evictTextures()
    }

    // MARK: Groups

    private struct Draw {
        var set: VkDescriptorSet?
        var first: UInt32
        var count: UInt32
        var backdrop: Bool
    }

    /// A render pass into an offscreen target: a group's items, or one step of its filters.
    private struct OffscreenPass {
        var target: OffscreenTarget
        var draws: [Draw]
        /// For a color matrix step.
        var matrix: ColorMatrix?
    }

    private struct GroupResult {
        var set: VkDescriptorSet?
        /// The target the group ended in, nil when the CPU drew it.
        var target: OffscreenTarget?
        var uv: SIMD4<Float>
        var nearest: Float
    }

    private static let pushStages = VK_SHADER_STAGE_VERTEX_BIT.rawValue | VK_SHADER_STAGE_FRAGMENT_BIT.rawValue
    /// The viewport and rotation (both shaders), then a color matrix's columns and offset (quad.frag).
    private static let pushFloats = 24

    private static func pushConstants(viewport: SIMD2<Float>, rotation: SIMD2<Float>, matrix: ColorMatrix?) -> [Float] {
        var push = [viewport.x, viewport.y, rotation.x, rotation.y]
        let m = matrix ?? .identity
        // Column j holds input j's coefficient in each output (GLSL's mat4 is column-major).
        for j in 0..<4 { push += [m.r[j], m.g[j], m.b[j], m.a[j]] }
        push += [m.offset.x, m.offset.y, m.offset.z, m.offset.w]
        return push
    }

    /// An upper bound on the instances `items` need, with their groups' items and filter steps.
    private static func instanceCount(_ items: [DrawItem]) -> Int {
        var n = 0
        for item in items {
            n += 1
            if case .group(let group) = item.fill { n += instanceCount(group.items) + group.filters.count * 6 }
        }
        return n
    }

    /// Makes the frame slot's targets free for this frame, and releases those it hasn't used for a while. The slot's
    /// fence has been waited on, so none is still being drawn.
    private func beginTargets(_ frame: FrameSlot) {
        let cutoff = frameNumber - Self.targetLifetime
        for target in frame.targets where target.lastUsed < cutoff { destroy(target) }
        frame.targets.removeAll { $0.lastUsed < cutoff }
        for target in frame.targets { target.inUse = false }
    }

    /// A free target of at least `width` by `height` in the frame slot: the smallest that fits, or a new one a little
    /// larger, so it fits the next frames' groups too.
    private func acquireTarget(_ frame: FrameSlot, width: Int, height: Int) throws -> OffscreenTarget {
        let w = max(1, width), h = max(1, height)
        if let best = frame.targets.filter({ !$0.inUse && $0.width >= w && $0.height >= h && $0.width * $0.height <= 4 * w * h + 65_536 })
            .min(by: { $0.width * $0.height < $1.width * $1.height }) {
            best.inUse = true
            best.lastUsed = frameNumber
            return best
        }
        func rounded(_ n: Int) -> Int { min(maxImageDimension, (n + 63) / 64 * 64) }
        let texture = GPUTexture(width: rounded(w), height: rounded(h))
        let target = OffscreenTarget(texture: texture)
        do {
            var info = VkImageCreateInfo()
            info.sType = VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO
            info.imageType = VK_IMAGE_TYPE_2D
            info.format = surfaceFormat.format
            info.extent = VkExtent3D(width: UInt32(texture.width), height: UInt32(texture.height), depth: 1)
            info.mipLevels = 1
            info.arrayLayers = 1
            info.samples = VK_SAMPLE_COUNT_1_BIT
            info.tiling = VK_IMAGE_TILING_OPTIMAL
            info.usage = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT.rawValue | VK_IMAGE_USAGE_SAMPLED_BIT.rawValue
            info.sharingMode = VK_SHARING_MODE_EXCLUSIVE
            info.initialLayout = VK_IMAGE_LAYOUT_UNDEFINED
            try check(vkCreateImage(device, &info, nil, &texture.image), "vkCreateImage(group)")
            var requirements = VkMemoryRequirements()
            vkGetImageMemoryRequirements(device, texture.image, &requirements)
            texture.memory = try allocate(requirements, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT.rawValue)
            try check(vkBindImageMemory(device, texture.image, texture.memory, 0), "vkBindImageMemory(group)")
            texture.view = try makeImageView(texture.image, format: surfaceFormat.format)
            try allocateDescriptorSet(for: texture)
            try withUnsafePointer(to: texture.view) { viewPtr in
                var fbInfo = VkFramebufferCreateInfo()
                fbInfo.sType = VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO
                fbInfo.renderPass = renderPassOffscreen
                fbInfo.attachmentCount = 1
                fbInfo.pAttachments = viewPtr
                fbInfo.width = UInt32(texture.width)
                fbInfo.height = UInt32(texture.height)
                fbInfo.layers = 1
                try check(vkCreateFramebuffer(device, &fbInfo, nil, &target.framebuffer), "vkCreateFramebuffer(group)")
            }
        } catch {
            destroy(target)
            throw error
        }
        target.inUse = true
        target.lastUsed = frameNumber
        frame.targets.append(target)
        return target
    }

    private func destroy(_ target: OffscreenTarget) {
        if let framebuffer = target.framebuffer { vkDestroyFramebuffer(device, framebuffer, nil) }
        target.framebuffer = nil
        destroy(target.texture)
    }

    /// Clears the whole target, so what the pass doesn't draw (and a downsample's odd edge reads) is clear, then draws.
    private func recordOffscreen(_ pass: OffscreenPass, cmd: VkCommandBuffer?, frame: FrameSlot) {
        let w = UInt32(pass.target.width), h = UInt32(pass.target.height)
        var clearValue = VkClearValue(color: VkClearColorValue(float32: (0, 0, 0, 0)))
        withUnsafePointer(to: &clearValue) { clearPtr in
            var info = VkRenderPassBeginInfo()
            info.sType = VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO
            info.renderPass = renderPassOffscreen
            info.framebuffer = pass.target.framebuffer
            info.renderArea = VkRect2D(offset: VkOffset2D(x: 0, y: 0), extent: VkExtent2D(width: w, height: h))
            info.clearValueCount = 1
            info.pClearValues = clearPtr
            vkCmdBeginRenderPass(cmd, &info, VK_SUBPASS_CONTENTS_INLINE)
        }
        vkCmdBindPipeline(cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, pipeline)
        var viewport = VkViewport(x: 0, y: 0, width: Float(w), height: Float(h), minDepth: 0, maxDepth: 1)
        vkCmdSetViewport(cmd, 0, 1, &viewport)
        var scissor = VkRect2D(offset: VkOffset2D(x: 0, y: 0), extent: VkExtent2D(width: w, height: h))
        vkCmdSetScissor(cmd, 0, 1, &scissor)
        // The group's pixels are the target's, upright.
        var push = Self.pushConstants(viewport: SIMD2(Float(w), Float(h)), rotation: SIMD2(1, 0), matrix: pass.matrix)
        vkCmdPushConstants(cmd, pipelineLayout, Self.pushStages, 0, UInt32(push.count * 4), &push)
        var buffer = frame.instances.buffer
        var offset: VkDeviceSize = 0
        vkCmdBindVertexBuffers(cmd, 0, 1, &buffer, &offset)
        var bound: VkDescriptorSet?
        for draw in pass.draws where draw.count > 0 {
            if draw.set != bound || bound == nil {
                var set = draw.set
                vkCmdBindDescriptorSets(cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, pipelineLayout, 0, 1, &set, 0, nil)
                bound = draw.set
            }
            vkCmdDraw(cmd, 4, draw.count, 0, draw.first)
        }
        vkCmdEndRenderPass(cmd)
    }

    /// The pass groups are drawn in: cleared, and left ready for sampling. It waits for earlier passes' reads of the
    /// target (a target is drawn into again once what read it has been recorded) and makes its writes visible to the
    /// fragment shaders that sample it after.
    private func makeOffscreenRenderPass() throws -> VkRenderPass? {
        var pass: VkRenderPass?
        var attachment = VkAttachmentDescription()
        attachment.format = surfaceFormat.format
        attachment.samples = VK_SAMPLE_COUNT_1_BIT
        attachment.loadOp = VK_ATTACHMENT_LOAD_OP_CLEAR
        attachment.storeOp = VK_ATTACHMENT_STORE_OP_STORE
        attachment.stencilLoadOp = VK_ATTACHMENT_LOAD_OP_DONT_CARE
        attachment.stencilStoreOp = VK_ATTACHMENT_STORE_OP_DONT_CARE
        attachment.initialLayout = VK_IMAGE_LAYOUT_UNDEFINED
        attachment.finalLayout = VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL
        var colorRef = VkAttachmentReference(attachment: 0, layout: VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL)
        var dependencies = [VkSubpassDependency](repeating: VkSubpassDependency(), count: 2)
        dependencies[0].srcSubpass = UInt32.max // VK_SUBPASS_EXTERNAL
        dependencies[0].dstSubpass = 0
        dependencies[0].srcStageMask = VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT.rawValue | VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT.rawValue
        dependencies[0].srcAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT.rawValue
        dependencies[0].dstStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT.rawValue
        dependencies[0].dstAccessMask = VK_ACCESS_COLOR_ATTACHMENT_READ_BIT.rawValue | VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT.rawValue
        dependencies[1].srcSubpass = 0
        dependencies[1].dstSubpass = UInt32.max
        dependencies[1].srcStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT.rawValue
        dependencies[1].srcAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT.rawValue
        dependencies[1].dstStageMask = VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT.rawValue
        dependencies[1].dstAccessMask = VK_ACCESS_SHADER_READ_BIT.rawValue
        try withUnsafePointer(to: &colorRef) { colorRefPtr in
            var subpass = VkSubpassDescription()
            subpass.pipelineBindPoint = VK_PIPELINE_BIND_POINT_GRAPHICS
            subpass.colorAttachmentCount = 1
            subpass.pColorAttachments = colorRefPtr
            var info = VkRenderPassCreateInfo()
            info.sType = VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO
            info.attachmentCount = 1
            info.subpassCount = 1
            info.dependencyCount = 2
            try withUnsafePointer(to: &attachment) { info.pAttachments = $0
                try withUnsafePointer(to: &subpass) { info.pSubpasses = $0
                    try dependencies.withUnsafeBufferPointer { info.pDependencies = $0.baseAddress
                        try check(vkCreateRenderPass(device, &info, nil, &pass), "vkCreateRenderPass(group)")
                    }
                }
            }
        }
        return pass
    }

    // MARK: Backdrops

    /// Whether `format` images can be blitted into a mipmapped RGBA texture.
    private static func canBlit(_ device: VkPhysicalDevice?, _ format: VkFormat) -> Bool {
        var source = VkFormatProperties(), target = VkFormatProperties()
        vkGetPhysicalDeviceFormatProperties(device, format, &source)
        vkGetPhysicalDeviceFormatProperties(device, VK_FORMAT_R8G8B8A8_UNORM, &target)
        let needed = VK_FORMAT_FEATURE_BLIT_SRC_BIT.rawValue | VK_FORMAT_FEATURE_BLIT_DST_BIT.rawValue
            | VK_FORMAT_FEATURE_SAMPLED_IMAGE_FILTER_LINEAR_BIT.rawValue
        return source.optimalTilingFeatures & VK_FORMAT_FEATURE_BLIT_SRC_BIT.rawValue != 0
            && target.optimalTilingFeatures & needed == needed
    }

    /// Makes the frame slot's backdrop texture (half the image's size, with mip levels) if it has none.
    private func prepareBackdrop(_ frame: FrameSlot) throws {
        let w = max(1, Int(extent.width) / 2), h = max(1, Int(extent.height) / 2)
        if let existing = frame.backdrop, existing.width == w, existing.height == h { return }
        if let existing = frame.backdrop { retire(existing) }
        frame.backdrop = nil
        var levels = 1
        while (max(w, h) >> levels) >= 4 { levels += 1 }
        let texture = GPUTexture(width: w, height: h)
        do {
            var info = VkImageCreateInfo()
            info.sType = VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO
            info.imageType = VK_IMAGE_TYPE_2D
            info.format = VK_FORMAT_R8G8B8A8_UNORM
            info.extent = VkExtent3D(width: UInt32(w), height: UInt32(h), depth: 1)
            info.mipLevels = UInt32(levels)
            info.arrayLayers = 1
            info.samples = VK_SAMPLE_COUNT_1_BIT
            info.tiling = VK_IMAGE_TILING_OPTIMAL
            info.usage = VK_IMAGE_USAGE_TRANSFER_DST_BIT.rawValue | VK_IMAGE_USAGE_TRANSFER_SRC_BIT.rawValue | VK_IMAGE_USAGE_SAMPLED_BIT.rawValue
            info.sharingMode = VK_SHARING_MODE_EXCLUSIVE
            info.initialLayout = VK_IMAGE_LAYOUT_UNDEFINED
            try check(vkCreateImage(device, &info, nil, &texture.image), "vkCreateImage(backdrop)")
            var requirements = VkMemoryRequirements()
            vkGetImageMemoryRequirements(device, texture.image, &requirements)
            texture.memory = try allocate(requirements, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT.rawValue)
            try check(vkBindImageMemory(device, texture.image, texture.memory, 0), "vkBindImageMemory(backdrop)")
            var viewInfo = VkImageViewCreateInfo()
            viewInfo.sType = VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO
            viewInfo.image = texture.image
            viewInfo.viewType = VK_IMAGE_VIEW_TYPE_2D
            viewInfo.format = VK_FORMAT_R8G8B8A8_UNORM
            viewInfo.subresourceRange = VkImageSubresourceRange(aspectMask: VK_IMAGE_ASPECT_COLOR_BIT.rawValue, baseMipLevel: 0,
                                                                levelCount: UInt32(levels), baseArrayLayer: 0, layerCount: 1)
            try check(vkCreateImageView(device, &viewInfo, nil, &texture.view), "vkCreateImageView(backdrop)")
            try allocateDescriptorSet(for: texture)
        } catch {
            destroy(texture)
            throw error
        }
        frame.backdrop = texture
        frame.backdropLevels = levels
    }

    /// Copies the image drawn so far (in the transfer-source layout) into the frame's backdrop texture at half
    /// size, fills in its mip levels, and leaves it ready for the fragment shader and the image ready to draw on.
    private func recordBackdropCopy(_ cmd: VkCommandBuffer?, image: VkImage?, frame: FrameSlot) {
        guard let backdrop = frame.backdrop else { return }
        let levels = frame.backdropLevels
        func barrier(_ image: VkImage?, _ level: Int, _ count: Int, from: VkImageLayout, to: VkImageLayout,
                     _ srcAccess: UInt32, _ dstAccess: UInt32) -> VkImageMemoryBarrier {
            var b = VkImageMemoryBarrier()
            b.sType = VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER
            b.srcAccessMask = srcAccess
            b.dstAccessMask = dstAccess
            b.oldLayout = from
            b.newLayout = to
            b.srcQueueFamilyIndex = UInt32.max
            b.dstQueueFamilyIndex = UInt32.max
            b.image = image
            b.subresourceRange = VkImageSubresourceRange(aspectMask: VK_IMAGE_ASPECT_COLOR_BIT.rawValue, baseMipLevel: UInt32(level),
                                                         levelCount: UInt32(count), baseArrayLayer: 0, layerCount: 1)
            return b
        }
        func blit(_ src: VkImage?, _ srcLevel: Int, _ sw: Int, _ sh: Int, _ srcLayout: VkImageLayout, _ dstLevel: Int, _ dw: Int, _ dh: Int) {
            var region = VkImageBlit()
            region.srcSubresource = VkImageSubresourceLayers(aspectMask: VK_IMAGE_ASPECT_COLOR_BIT.rawValue, mipLevel: UInt32(srcLevel), baseArrayLayer: 0, layerCount: 1)
            region.dstSubresource = VkImageSubresourceLayers(aspectMask: VK_IMAGE_ASPECT_COLOR_BIT.rawValue, mipLevel: UInt32(dstLevel), baseArrayLayer: 0, layerCount: 1)
            region.srcOffsets = (VkOffset3D(x: 0, y: 0, z: 0), VkOffset3D(x: Int32(sw), y: Int32(sh), z: 1))
            region.dstOffsets = (VkOffset3D(x: 0, y: 0, z: 0), VkOffset3D(x: Int32(dw), y: Int32(dh), z: 1))
            vkCmdBlitImage(cmd, src, srcLayout, backdrop.image, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, &region, VK_FILTER_LINEAR)
        }
        let transfer = VK_PIPELINE_STAGE_TRANSFER_BIT.rawValue
        // The pass's color writes before the copy reads them; earlier backdrop draws' reads before the overwrite.
        var start = [
            barrier(image, 0, 1, from: VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, to: VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
                    VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT.rawValue, VK_ACCESS_TRANSFER_READ_BIT.rawValue),
            barrier(backdrop.image, 0, levels, from: VK_IMAGE_LAYOUT_UNDEFINED, to: VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
                    0, VK_ACCESS_TRANSFER_WRITE_BIT.rawValue),
        ]
        vkCmdPipelineBarrier(cmd, VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT.rawValue | VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT.rawValue,
                             transfer, 0, 0, nil, 0, nil, UInt32(start.count), &start)
        blit(image, 0, Int(extent.width), Int(extent.height), VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, 0, backdrop.width, backdrop.height)
        var w = backdrop.width, h = backdrop.height
        for level in 1..<max(levels, 1) {
            var ready = barrier(backdrop.image, level - 1, 1, from: VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, to: VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
                                VK_ACCESS_TRANSFER_WRITE_BIT.rawValue, VK_ACCESS_TRANSFER_READ_BIT.rawValue)
            vkCmdPipelineBarrier(cmd, transfer, transfer, 0, 0, nil, 0, nil, 1, &ready)
            let nw = max(1, w / 2), nh = max(1, h / 2)
            blit(backdrop.image, level - 1, w, h, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, level, nw, nh)
            w = nw; h = nh
        }
        var finish: [VkImageMemoryBarrier] = []
        if levels > 1 {
            finish.append(barrier(backdrop.image, 0, levels - 1, from: VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, to: VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,
                                  VK_ACCESS_TRANSFER_READ_BIT.rawValue, VK_ACCESS_SHADER_READ_BIT.rawValue))
        }
        finish.append(barrier(backdrop.image, levels - 1, 1, from: VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, to: VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,
                              VK_ACCESS_TRANSFER_WRITE_BIT.rawValue, VK_ACCESS_SHADER_READ_BIT.rawValue))
        vkCmdPipelineBarrier(cmd, transfer, VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT.rawValue, 0, 0, nil, 0, nil, UInt32(finish.count), &finish)
        // The copy's reads of the image before the next pass draws on it.
        var resume = barrier(image, 0, 1, from: VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, to: VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
                             VK_ACCESS_TRANSFER_READ_BIT.rawValue, VK_ACCESS_COLOR_ATTACHMENT_READ_BIT.rawValue | VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT.rawValue)
        vkCmdPipelineBarrier(cmd, transfer, VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT.rawValue, 0, 0, nil, 0, nil, 1, &resume)
    }

    @inline(__always)
    private func store(_ v: SIMD4<Float>, _ p: UnsafeMutablePointer<Float>) {
        p[0] = v.x; p[1] = v.y; p[2] = v.z; p[3] = v.w
    }

    private func recordUploads(_ uploads: [Upload], staging: HostBuffer, cmd: VkCommandBuffer?) {
        func barrier(_ image: VkImage?, from: VkImageLayout, to: VkImageLayout, srcAccess: UInt32, dstAccess: UInt32) -> VkImageMemoryBarrier {
            var b = VkImageMemoryBarrier()
            b.sType = VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER
            b.srcAccessMask = srcAccess
            b.dstAccessMask = dstAccess
            b.oldLayout = from
            b.newLayout = to
            b.srcQueueFamilyIndex = UInt32.max // VK_QUEUE_FAMILY_IGNORED
            b.dstQueueFamilyIndex = UInt32.max
            b.image = image
            b.subresourceRange = Self.colorRange
            return b
        }
        // Earlier frames may still be sampling a texture that's being replaced: wait for their fragment
        // shaders, then discard the old contents.
        var before = uploads.map {
            barrier($0.texture.image, from: VK_IMAGE_LAYOUT_UNDEFINED, to: VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
                    srcAccess: 0, dstAccess: VK_ACCESS_TRANSFER_WRITE_BIT.rawValue)
        }
        vkCmdPipelineBarrier(cmd, VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT.rawValue | VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT.rawValue,
                             VK_PIPELINE_STAGE_TRANSFER_BIT.rawValue, 0, 0, nil, 0, nil, UInt32(before.count), &before)
        var offset = 0
        let base = staging.mapped!
        for upload in uploads {
            let bytes = upload.bitmap.pixels.count
            upload.bitmap.pixels.withUnsafeBytes { (base + offset).copyMemory(from: $0.baseAddress!, byteCount: bytes) }
            var region = VkBufferImageCopy()
            region.bufferOffset = VkDeviceSize(offset)
            region.imageSubresource = VkImageSubresourceLayers(aspectMask: VK_IMAGE_ASPECT_COLOR_BIT.rawValue, mipLevel: 0,
                                                               baseArrayLayer: 0, layerCount: 1)
            region.imageExtent = VkExtent3D(width: UInt32(upload.bitmap.width), height: UInt32(upload.bitmap.height), depth: 1)
            vkCmdCopyBufferToImage(cmd, staging.buffer, upload.texture.image, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, &region)
            offset += bytes
        }
        var after = uploads.map {
            barrier($0.texture.image, from: VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, to: VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,
                    srcAccess: VK_ACCESS_TRANSFER_WRITE_BIT.rawValue, dstAccess: VK_ACCESS_SHADER_READ_BIT.rawValue)
        }
        vkCmdPipelineBarrier(cmd, VK_PIPELINE_STAGE_TRANSFER_BIT.rawValue, VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT.rawValue,
                             0, 0, nil, 0, nil, UInt32(after.count), &after)
    }

    // MARK: Textures

    /// The GPU copy of `t`, queuing an upload when it's new or its pixels changed.
    private func texture(for t: Texture, uploads: inout [Upload]) throws -> GPUTexture? {
        let w = t.bitmap.width, h = t.bitmap.height
        guard w > 0, h > 0, w <= maxImageDimension, h <= maxImageDimension, t.bitmap.pixels.count >= w * h * 4 else { return nil }
        if let existing = textures[t.id] {
            existing.lastUsed = frameNumber
            if existing.version == t.version { return existing }
            if existing.width == w && existing.height == h {
                // Same size: overwrite in place; the upload's barrier waits for earlier frames' reads.
                if !uploads.contains(where: { $0.texture === existing }) {
                    uploads.append(Upload(texture: existing, bitmap: t.bitmap, fresh: false))
                }
                existing.version = t.version
                return existing
            }
            retire(existing)
            textures[t.id] = nil
        }
        let gpu = try makeTexture(width: w, height: h)
        gpu.version = t.version
        gpu.lastUsed = frameNumber
        textures[t.id] = gpu
        uploads.append(Upload(texture: gpu, bitmap: t.bitmap, fresh: true))
        return gpu
    }

    private func makeTexture(width: Int, height: Int) throws -> GPUTexture {
        let texture = GPUTexture(width: width, height: height)
        do {
            var info = VkImageCreateInfo()
            info.sType = VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO
            info.imageType = VK_IMAGE_TYPE_2D
            info.format = VK_FORMAT_R8G8B8A8_UNORM
            info.extent = VkExtent3D(width: UInt32(width), height: UInt32(height), depth: 1)
            info.mipLevels = 1
            info.arrayLayers = 1
            info.samples = VK_SAMPLE_COUNT_1_BIT
            info.tiling = VK_IMAGE_TILING_OPTIMAL
            info.usage = VK_IMAGE_USAGE_TRANSFER_DST_BIT.rawValue | VK_IMAGE_USAGE_SAMPLED_BIT.rawValue
            info.sharingMode = VK_SHARING_MODE_EXCLUSIVE
            info.initialLayout = VK_IMAGE_LAYOUT_UNDEFINED
            try check(vkCreateImage(device, &info, nil, &texture.image), "vkCreateImage")
            var requirements = VkMemoryRequirements()
            vkGetImageMemoryRequirements(device, texture.image, &requirements)
            texture.memory = try allocate(requirements, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT.rawValue)
            try check(vkBindImageMemory(device, texture.image, texture.memory, 0), "vkBindImageMemory")
            texture.view = try makeImageView(texture.image, format: VK_FORMAT_R8G8B8A8_UNORM)
            try allocateDescriptorSet(for: texture)
        } catch {
            destroy(texture)
            throw error
        }
        return texture
    }

    private func allocateDescriptorSet(for texture: GPUTexture) throws {
        func tryAllocate(_ pool: VkDescriptorPool?) -> VkDescriptorSet? {
            var layout = setLayout
            var set: VkDescriptorSet?
            let ok = withUnsafePointer(to: &layout) { layoutPtr -> Bool in
                var info = VkDescriptorSetAllocateInfo()
                info.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO
                info.descriptorPool = pool
                info.descriptorSetCount = 1
                info.pSetLayouts = layoutPtr
                return vkAllocateDescriptorSets(device, &info, &set) == VK_SUCCESS
            }
            return ok ? set : nil
        }
        for pool in descriptorPools.reversed() {
            if let set = tryAllocate(pool) { texture.descriptorSet = set; texture.pool = pool; break }
        }
        if texture.descriptorSet == nil {
            let setsPerPool: UInt32 = 256
            let sizes = [VkDescriptorPoolSize(type: VK_DESCRIPTOR_TYPE_SAMPLED_IMAGE, descriptorCount: setsPerPool),
                         VkDescriptorPoolSize(type: VK_DESCRIPTOR_TYPE_SAMPLER, descriptorCount: setsPerPool * 3)]
            var pool: VkDescriptorPool?
            try sizes.withUnsafeBufferPointer { sizesPtr in
                var info = VkDescriptorPoolCreateInfo()
                info.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO
                info.flags = VK_DESCRIPTOR_POOL_CREATE_FREE_DESCRIPTOR_SET_BIT.rawValue
                info.maxSets = setsPerPool
                info.poolSizeCount = UInt32(sizes.count)
                info.pPoolSizes = sizesPtr.baseAddress
                try check(vkCreateDescriptorPool(device, &info, nil, &pool), "vkCreateDescriptorPool")
            }
            descriptorPools.append(pool)
            guard let set = tryAllocate(pool) else { throw VulkanError("vkAllocateDescriptorSets failed") }
            texture.descriptorSet = set
            texture.pool = pool
        }
        var imageInfo = VkDescriptorImageInfo(sampler: nil, imageView: texture.view, imageLayout: VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL)
        withUnsafePointer(to: &imageInfo) { imagePtr in
            var write = VkWriteDescriptorSet()
            write.sType = VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET
            write.dstSet = texture.descriptorSet
            write.dstBinding = 0
            write.descriptorCount = 1
            write.descriptorType = VK_DESCRIPTOR_TYPE_SAMPLED_IMAGE
            write.pImageInfo = imagePtr
            vkUpdateDescriptorSets(device, 1, &write, 0, nil)
        }
    }

    private func evictTextures() {
        let cutoff = frameNumber - Self.textureLifetime
        guard textures.values.contains(where: { $0.lastUsed < cutoff }) else { return }
        for (id, texture) in textures where texture.lastUsed < cutoff {
            retire(texture)
            textures[id] = nil
        }
    }

    /// Destroys `texture` once the frames that may use it are done.
    private func retire(_ texture: GPUTexture) {
        garbage.append((frameNumber, texture))
    }

    private func collectGarbage() {
        // Called after waiting for the fence of frame `frameNumber - framesInFlight`.
        let done = frameNumber - Self.framesInFlight
        guard garbage.contains(where: { $0.frame <= done }) else { return }
        let ready = garbage.filter { $0.frame <= done }
        garbage.removeAll { $0.frame <= done }
        for item in ready { destroy(item.texture) }
    }

    private func destroy(_ texture: GPUTexture) {
        if let set = texture.descriptorSet {
            var s: VkDescriptorSet? = set
            vkFreeDescriptorSets(device, texture.pool, 1, &s)
        }
        if let view = texture.view { vkDestroyImageView(device, view, nil) }
        if let image = texture.image { vkDestroyImage(device, image, nil) }
        if let memory = texture.memory { vkFreeMemory(device, memory, nil) }
        texture.descriptorSet = nil
        texture.view = nil
        texture.image = nil
        texture.memory = nil
    }

    // MARK: Memory

    fileprivate func allocate(_ requirements: VkMemoryRequirements, _ wanted: UInt32) throws -> VkDeviceMemory? {
        let types = withUnsafeBytes(of: memoryProperties.memoryTypes) { Array($0.bindMemory(to: VkMemoryType.self)) }
        let count = Int(memoryProperties.memoryTypeCount)
        func find(_ flags: UInt32) -> Int? {
            (0..<count).first { requirements.memoryTypeBits & (1 << UInt32($0)) != 0 && types[$0].propertyFlags & flags == flags }
        }
        guard let index = find(wanted) ?? (wanted == VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT.rawValue ? find(0) : nil) else {
            throw VulkanError("no memory type with flags \(wanted)")
        }
        var info = VkMemoryAllocateInfo()
        info.sType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO
        info.allocationSize = requirements.size
        info.memoryTypeIndex = UInt32(index)
        var memory: VkDeviceMemory?
        try check(vkAllocateMemory(device, &info, nil, &memory), "vkAllocateMemory(\(requirements.size))")
        return memory
    }

    fileprivate func makeHostBuffer(size: Int, usage: VkBufferUsageFlagBits) throws -> (VkBuffer?, VkDeviceMemory?, UnsafeMutableRawPointer?) {
        var info = VkBufferCreateInfo()
        info.sType = VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO
        info.size = VkDeviceSize(size)
        info.usage = usage.rawValue
        info.sharingMode = VK_SHARING_MODE_EXCLUSIVE
        var buffer: VkBuffer?
        try check(vkCreateBuffer(device, &info, nil, &buffer), "vkCreateBuffer")
        var requirements = VkMemoryRequirements()
        vkGetBufferMemoryRequirements(device, buffer, &requirements)
        let memory: VkDeviceMemory?
        do {
            memory = try allocate(requirements, VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT.rawValue | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT.rawValue)
        } catch {
            vkDestroyBuffer(device, buffer, nil)
            throw error
        }
        var mapped: UnsafeMutableRawPointer?
        let bound = vkBindBufferMemory(device, buffer, memory, 0)
        let result = bound == VK_SUCCESS ? vkMapMemory(device, memory, 0, VkDeviceSize(size), 0, &mapped) : bound
        if result != VK_SUCCESS {
            vkDestroyBuffer(device, buffer, nil)
            vkFreeMemory(device, memory, nil)
            try check(result, "vkMapMemory")
        }
        return (buffer, memory, mapped)
    }

    fileprivate func destroyHostBuffer(_ buffer: HostBuffer) {
        if let memory = buffer.memory { vkFreeMemory(device, memory, nil) }
        if let b = buffer.buffer { vkDestroyBuffer(device, b, nil) }
        buffer.memory = nil
        buffer.buffer = nil
        buffer.mapped = nil
        buffer.size = 0
    }

    // MARK: Teardown

    private func destroyAll() {
        guard let device else {
            destroyMessenger()
            if let surface { vkDestroySurfaceKHR(instance, surface, nil) }
            if let instance { vkDestroyInstance(instance, nil) }
            surface = nil
            instance = nil
            return
        }
        vkDeviceWaitIdle(device)
        for item in garbage { destroy(item.texture) }
        garbage = []
        for texture in textures.values { destroy(texture) }
        textures = [:]
        if let white { destroy(white) }
        white = nil
        destroySwapchainResources()
        destroySwapchain()
        for frame in frames {
            if let backdrop = frame.backdrop { destroy(backdrop) }
            for target in frame.targets { destroy(target) }
            frame.targets = []
            destroyHostBuffer(frame.instances)
            destroyHostBuffer(frame.staging)
            vkDestroyFence(device, frame.fence, nil)
            vkDestroySemaphore(device, frame.imageAcquired, nil)
            vkDestroyCommandPool(device, frame.commandPool, nil)
        }
        frames = []
        for pool in descriptorPools { vkDestroyDescriptorPool(device, pool, nil) }
        descriptorPools = []
        vkDestroyPipeline(device, pipeline, nil)
        vkDestroyPipelineLayout(device, pipelineLayout, nil)
        vkDestroyDescriptorSetLayout(device, setLayout, nil)
        vkDestroySampler(device, linearSampler, nil)
        vkDestroySampler(device, nearestSampler, nil)
        vkDestroySampler(device, mipSampler, nil)
        vkDestroyRenderPass(device, renderPass, nil)
        vkDestroyRenderPass(device, renderPassClearToCopy, nil)
        vkDestroyRenderPass(device, renderPassLoadToCopy, nil)
        vkDestroyRenderPass(device, renderPassLoadToPresent, nil)
        vkDestroyRenderPass(device, renderPassOffscreen, nil)
        vkDestroyDevice(device, nil)
        self.device = nil
        destroyMessenger()
        if let surface { vkDestroySurfaceKHR(instance, surface, nil) }
        if let instance { vkDestroyInstance(instance, nil) }
        surface = nil
        instance = nil
    }

    private func destroyMessenger() {
        guard let messenger = debugMessenger else { return }
        typealias Destroy = @convention(c) (VkInstance?, VkDebugUtilsMessengerEXT?, UnsafePointer<VkAllocationCallbacks>?) -> Void
        if let destroy = vkGetInstanceProcAddr(instance, "vkDestroyDebugUtilsMessengerEXT").map({ unsafeBitCast($0, to: Destroy.self) }) {
            destroy(instance, messenger, nil)
        }
        debugMessenger = nil
    }

    fileprivate static func log(_ priority: Int32, _ message: String) {
        auk_log(priority, "UIKit", message)
    }
}

// MARK: - Helpers

private final class FrameSlot {
    var commandPool: VkCommandPool?
    var commandBuffer: VkCommandBuffer?
    var fence: VkFence?
    var imageAcquired: VkSemaphore?
    let instances = HostBuffer()
    let staging = HostBuffer()
    /// The frame drawn so far at half size with its mip levels, which backdrops blur; made when first needed.
    var backdrop: GPUTexture?
    var backdropLevels = 1
    /// Offscreen targets for groups, reused from frame to frame.
    var targets: [OffscreenTarget] = []
}

/// An image a group is drawn into and then sampled from.
private final class OffscreenTarget {
    let texture: GPUTexture
    var framebuffer: VkFramebuffer?
    /// Taken in the current frame: no other pass may draw into it until it's given back.
    var inUse = false
    var lastUsed = 0

    var width: Int { texture.width }
    var height: Int { texture.height }

    init(texture: GPUTexture) { self.texture = texture }
}

/// A persistently mapped, host-coherent buffer that grows on demand. Only grown after its frame slot's
/// fence has been waited on, so the old buffer is no longer in use.
private final class HostBuffer {
    var buffer: VkBuffer?
    var memory: VkDeviceMemory?
    var mapped: UnsafeMutableRawPointer?
    var size = 0

    func reserve(_ bytes: Int, usage: VkBufferUsageFlagBits, presenter: VulkanPresenter) throws {
        guard bytes > size || buffer == nil else { return }
        presenter.destroyHostBuffer(self)
        var newSize = 64 * 1024
        while newSize < bytes { newSize *= 2 }
        (buffer, memory, mapped) = try presenter.makeHostBuffer(size: newSize, usage: usage)
        size = newSize
    }
}

private final class GPUTexture {
    let width: Int
    let height: Int
    var version = 0
    var lastUsed = 0
    var image: VkImage?
    var memory: VkDeviceMemory?
    var view: VkImageView?
    var descriptorSet: VkDescriptorSet?
    var pool: VkDescriptorPool?

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }
}

struct VulkanError: Error, CustomStringConvertible {
    let description: String
    let result: VkResult?
    /// The presenter can't recover: the device or surface is gone, or the swapchain can't be rebuilt.
    let isFatal: Bool

    init(_ description: String, result: VkResult? = nil, fatal: Bool = false) {
        self.description = description
        self.result = result
        isFatal = fatal || result == VK_ERROR_DEVICE_LOST || result == VK_ERROR_SURFACE_LOST_KHR
    }
}

private func check(_ result: VkResult, _ what: String) throws {
    guard result == VK_SUCCESS else { throw VulkanError("\(what) failed with VkResult \(result.rawValue)", result: result) }
}

/// `check` for a call made once a frame has acquired its swapchain image: a failure there leaves the image
/// unpresented, its semaphore signaled or the frame's fence unsignaled (a later wait on it would never
/// return), so the presenter can't go on.
private func checkAcquired(_ result: VkResult, _ what: String) throws {
    guard result == VK_SUCCESS else { throw VulkanError("\(what) failed with VkResult \(result.rawValue)", result: result, fatal: true) }
}

/// Logs a validation layer message: errors at error priority, the rest as warnings.
private let validationMessage: PFN_vkDebugUtilsMessengerCallbackEXT = { severity, _, data, _ in
    // Messages are counted on a plain global, as the layer may call from any thread Vulkan is used on: here,
    // the main thread only.
    validationMessageCount += 1
    guard validationMessageCount <= 200 else { return 0 }
    let message = data?.pointee.pMessage.map { String(cString: $0) } ?? "(no message)"
    let error = severity.rawValue & VK_DEBUG_UTILS_MESSAGE_SEVERITY_ERROR_BIT_EXT.rawValue != 0
    auk_log(error ? 6 : 5, "UIKit", "Vulkan validation \(error ? "error" : "warning"): \(message)")
    if validationMessageCount == 200 { auk_log(5, "UIKit", "Vulkan validation: further messages not logged") }
    return 0 // VK_FALSE: don't abort the call
}
nonisolated(unsafe) private var validationMessageCount = 0

/// Calls `body` with a C array of C strings that live for the call.
private func withCStrings<R>(_ strings: [String], _ body: (UnsafePointer<UnsafePointer<CChar>?>) throws -> R) rethrows -> R {
    let copies = strings.map { UnsafePointer(strdup($0)) }
    defer { for copy in copies { free(UnsafeMutablePointer(mutating: copy)) } }
    return try copies.withUnsafeBufferPointer { try body($0.baseAddress!) }
}
#endif
