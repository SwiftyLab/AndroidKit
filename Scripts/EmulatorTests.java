// Run from the repository root with JDK 17. ImageIO keeps snapshot comparisons independent of host tools.
import java.awt.image.BufferedImage;
import java.io.*;
import java.nio.file.*;
import java.security.KeyStore;
import java.util.*;
import java.util.concurrent.TimeUnit;
import java.util.regex.Pattern;
import javax.imageio.ImageIO;

class EmulatorTests {
    static final String APP = "com.soumyamahunt.emulatortests";
    static final Path OUTPUT = Path.of("build/emulator-tests");
    static final Path GOLDENS = Path.of("Examples/EmulatorTests/Snapshots");
    static final int WIDTH = 720, HEIGHT = 1280;
    final List<String> adb;
    final boolean record;
    // --no-snapshots: run every check but only save the screens (another API level or device renders differently).
    boolean snapshots = true;
    final Set<String> passed = new TreeSet<>();
    final List<String> screens = new ArrayList<>();
    final Set<String> recorded = new LinkedHashSet<>();
    // The device's settings before this run changed them, restored on every exit, Ctrl-C included.
    final Map<String, String> originalProperties = new LinkedHashMap<>();
    String originalSize, originalDensity;
    final List<String> originalCutouts = new ArrayList<>();
    volatile boolean audioGranted, restored;
    String pid;
    String suiteLog = "suite.log";
    int events;

    EmulatorTests(String executable, String serial, boolean record) {
        adb = List.of(executable, "-s", serial);
        this.record = record;
    }

    public static void main(String[] args) throws Exception {
        var options = new HashSet<>(Arrays.asList(args).subList(Math.min(2, args.length), args.length));
        var known = Set.of("--record", "--no-snapshots", "--environments");
        if (args.length < 2 || !known.containsAll(options)) {
            throw new IllegalArgumentException("Expected adb path, emulator serial and optional --record, --no-snapshots or --environments");
        }
        boolean record = options.contains("--record");
        if (record && System.getenv("CI") != null) {
            throw new IllegalArgumentException("Snapshot recording disabled in CI");
        }
        if (record && options.contains("--no-snapshots")) throw new IllegalArgumentException("--record needs snapshots");
        Files.createDirectories(OUTPUT);
        var tests = new EmulatorTests(args[0], args[1], record);
        tests.snapshots = !options.contains("--no-snapshots");
        if (options.contains("--environments")) tests.runEnvironments(); else tests.run();
    }

    byte[] command(String... args) throws Exception {
        // Installing the APK or pushing fixtures takes longer than a shell command on a slow CI emulator.
        boolean transfer = args.length > 0 && (args[0].equals("install") || args[0].equals("push"));
        return command(transfer ? 300 : 45, args);
    }

    byte[] command(long seconds, String... args) throws Exception {
        var cmd = new ArrayList<>(adb);
        Collections.addAll(cmd, args);
        Path file = Files.createTempFile(OUTPUT, "adb-", ".tmp");
        try {
            var process = new ProcessBuilder(cmd).redirectOutput(file.toFile())
                .redirectError(ProcessBuilder.Redirect.INHERIT).start();
            if (!process.waitFor(seconds, TimeUnit.SECONDS)) {
                process.destroyForcibly();
                throw new IOException("Timed out running " + cmd);
            }
            if (process.exitValue() != 0) throw new IOException(cmd + " failed " + Files.readString(file));
            return Files.readAllBytes(file);
        } finally {
            Files.deleteIfExists(file);
        }
    }

    String text(String... args) throws Exception {
        return new String(command(args), java.nio.charset.StandardCharsets.UTF_8).trim();
    }

    // A camera cutout (as on a Pixel 6 profile) makes the status bar taller and moves every screen down.
    // Snapshots are recorded without one, so turn off the emulated cutout for the run.
    void hideCutouts() throws Exception {
        var enabled = Pattern.compile("^\\[x\\] (\\S*display\\.cutout\\.emulation\\S*)", Pattern.MULTILINE)
            .matcher(text("shell", "cmd", "overlay", "list", "android"));
        while (enabled.find()) originalCutouts.add(enabled.group(1));
        for (String cutout : originalCutouts) command("shell", "cmd", "overlay", "disable", cutout);
    }

    String override(String setting) throws Exception {
        var match = Pattern.compile("Override " + setting + ": (\\S+)").matcher(text("shell", "wm", setting));
        return match.find() ? match.group(1) : "reset";
    }

    // The emulator has no permanent fixture key. Pass a fresh pair directly to the test app's
    // private directory. Neither the APK nor the uploaded reports contain this file.
    void stageLoopbackIdentity() throws Exception {
        Path dir = Files.createTempDirectory("emulator-loopback");
        Path store = dir.resolve("loopback.p12");
        try {
            String password = UUID.randomUUID().toString();
            Process tool = new ProcessBuilder(Path.of(System.getProperty("java.home"), "bin", "keytool").toString(),
                    "-genkeypair", "-alias", "loopback", "-storetype", "PKCS12", "-keystore", store.toString(),
                    "-storepass", password, "-keyalg", "EC", "-groupname", "secp256r1", "-validity", "2",
                    "-dname", "CN=Loopback", "-ext", "SAN=ip:127.0.0.1", "-ext", "EKU=serverAuth").inheritIO().start();
            if (tool.waitFor() != 0) throw new IOException("Could not generate loopback identity");
            KeyStore identity = KeyStore.getInstance(store.toFile(), password.toCharArray());
            var args = new ArrayList<>(adb);
            args.addAll(List.of("shell", "-T", "run-as", APP, "sh", "-c", "'mkdir -p cache && cat > cache/loopback.bin'"));
            Process copy = new ProcessBuilder(args).redirectError(ProcessBuilder.Redirect.INHERIT).start();
            try (var data = new DataOutputStream(copy.getOutputStream())) {
                byte[] key = identity.getKey("loopback", password.toCharArray()).getEncoded();
                data.writeInt(key.length);
                data.write(key);
                data.write(identity.getCertificate("loopback").getEncoded());
            }
            if (copy.waitFor() != 0) throw new IOException("Couldn't stage the private loopback fixture");
        } finally {
            Files.deleteIfExists(store);
            Files.deleteIfExists(dir);
        }
    }

    void run() throws Exception {
        if (!text("shell", "getprop", "ro.kernel.qemu").equals("1")) {
            throw new IllegalStateException("Use an Android emulator");
        }
        Files.deleteIfExists(OUTPUT.resolve("failure.png"));
        Files.deleteIfExists(OUTPUT.resolve("activity.profraw"));
        Files.deleteIfExists(OUTPUT.resolve("recovery.profraw"));
        // Every check reads the log from the start: make it big enough that nothing scrolls out.
        command("logcat", "-G", "16M");
        command("logcat", "-c");
        Runtime.getRuntime().addShutdownHook(new Thread(this::restoreDevice));
        System.out.println(text("install", "-r", "build/EmulatorTests.apk"));
        // The previous run records denied permission requests in the test app's preferences.
        if (!text("shell", "pm", "clear", APP).equals("Success")) {
            throw new IOException("Could not reset test app state");
        }
        stageLoopbackIdentity();
        originalSize = override("size");
        originalDensity = override("density");
        hideCutouts();
        try {
            command("shell", "wm", "size", WIDTH + "x" + HEIGHT);
            command("shell", "wm", "density", "320");
            command("shell", "input", "keyevent", "KEYCODE_WAKEUP");
            command("shell", "wm", "dismiss-keyguard");
            String access = "debug.uikit.accessibility", ime = "debug.uikit.ime";
            String oldAccess = text("shell", "getprop", access), oldIme = text("shell", "getprop", ime);
            try {
                setDebugProperty(access, "1");
                setDebugProperty(ime, "1");
                System.out.println(text("shell", "am", "start", "-W", "-S", "-n", APP + "/.TestActivity"));
                pid = text("shell", "pidof", "-s", APP);
                awaitScreen("texture-1");
                checkPanel(0xff0000, 0x00ff00);
                tap(180, 320, "texture-2");
                checkPanel(0x00ff00, 0xff0000);
                tap(180, 320, "backdrop");
            } finally {
                try { setDebugProperty(ime, oldIme); }
                finally { setDebugProperty(access, oldAccess); }
            }
            checkBackdrop();
            tap(180, 320, "welcome");
            stableFrame();
            tap(180, 320, "studio");
            testUIKitControls();
            testSwiftUIControls();
            testControllerStacks();
            testWorkshopJourneys();
            verifyCoverage();
            snapshot("browse");
            // Exercise a window resize with an active Vulkan surface and the browsing state still visible.
            int taller = HEIGHT + 160;
            command("shell", "wm", "size", WIDTH + "x" + taller);
            stableFrame(taller);
            command("shell", "wm", "size", WIDTH + "x" + HEIGHT);
            compare("browse", "restored-size", stableFrame());
            tap(270, 126, "ceramics");
            snapshot("ceramics");
            tap(180, 250, "detail");
            snapshot("detail");
            // Disabled submit must leave the detail screen unchanged.
            tap(180, 550, null);
            compare("detail", "disabled", stableFrame());
            tap(100, 58, "ceramics");
            compare("ceramics", "back", stableFrame());
            tap(180, 250, "detail");
            compare("detail", "reopened", stableFrame());
            tap(180, 410, "selected");
            snapshot("selected");
            tap(180, 550, "confirmed");
            snapshot("confirmed");
            tap(180, 550, "browse");
            compare("browse", "reset", stableFrame());
            readEvents();
            verifyPlatform();
            if (!Files.readString(OUTPUT.resolve("suite.log")).contains("[suite] rejected intent ")) {
                throw new AssertionError("The test activity did not intercept any outgoing intents");
            }
            finishActivity("activity");
            testRendererRecovery();
            testProcessRestore();
            if (record) {
                // Commit new references only after repeated states and module coverage have passed.
                Files.createDirectories(GOLDENS);
                for (String file : recorded) {
                    Files.copy(OUTPUT.resolve(file), GOLDENS.resolve(file), StandardCopyOption.REPLACE_EXISTING);
                }
            }
            System.out.println("Passed " + passed.size() + " checks and " + screens.size() + " screen transitions");
        } catch (Exception | AssertionError error) {
            Files.write(OUTPUT.resolve("failure.png"), command("exec-out", "screencap", "-p"));
            throw error;
        } finally {
            restoreDevice();
        }
    }

    // Puts back everything this run changed on the device. It runs at the end of run() and from the shutdown
    // hook, so an interrupted run doesn't leave the emulator resized or with debug properties set. Each step is
    // tried on its own, so a failure here doesn't hide the error that ended the run.
    synchronized void restoreDevice() {
        if (restored) return;
        restored = true;
        var steps = new ArrayList<String[]>();
        steps.add(new String[] {"shell", "am", "force-stop", APP});
        if (audioGranted) steps.add(new String[] {"shell", "pm", "revoke", APP, "android.permission.RECORD_AUDIO"});
        originalProperties.forEach((key, value) ->
            steps.add(new String[] {"shell", "setprop", key, value.isEmpty() ? "''" : value}));
        if (originalSize != null) steps.add(new String[] {"shell", "wm", "size", originalSize});
        if (originalDensity != null) steps.add(new String[] {"shell", "wm", "density", originalDensity});
        for (String cutout : originalCutouts) steps.add(new String[] {"shell", "cmd", "overlay", "enable", cutout});
        for (String[] step : steps) {
            try {
                command(step);
            } catch (Exception error) {
                System.err.println("Couldn't restore the device with adb " + String.join(" ", step) + ": " + error);
            }
        }
    }

    // The package test process has no activity or window. Check the actual NDK presenter here,
    // including a mid-run fallback that could otherwise produce identical screenshots.
    void verifyPlatform() throws Exception {
        if (!passed.contains("Imported policy order")) {
            throw new AssertionError("Missing the imported trust policy check");
        }
        String log = text("logcat", "-d", "--pid=" + pid, "-v", "raw", "-s", "UIKit:I");
        Files.writeString(OUTPUT.resolve("platform.log"), log);
        verifyValidation(log);
        if (!log.contains("Bundle.main: ")) {
            throw new AssertionError("Missing the main bundle. See platform.log");
        }
        if (!log.contains("JNI services: ") || !log.contains("Text input bridge installed")) {
            throw new AssertionError("Missing Android services or input connection. See platform.log");
        }
        if (!log.contains("Rendering with vulkan") || !log.contains("Vulkan device: ")
                || log.contains("switching to software rendering")) {
            throw new AssertionError("Expected Vulkan presentation throughout the test. See platform.log");
        }
    }

    void verifyValidation(String log) {
        if (!Boolean.getBoolean("androidkit.validation")) return;
        if (!log.contains("Vulkan validation enabled (VK_LAYER_KHRONOS_validation)")) {
            throw new AssertionError("Vulkan validation was requested but the layer did not load");
        }
        if (log.contains("Vulkan validation error:")) {
            throw new AssertionError("Vulkan reported a validation error. See the platform log");
        }
    }

    void testUIKitControls() throws Exception {
        snapshot("studio");
        tap(294, 116, null); // switch
        tap(308, 180, null); // stepper
        // Android can coalesce the last move before touch-up. Leave room past the 80% assertion.
        command("shell", "input", "swipe", "360", "500", "660", "500", "900");
        tap(286, 315, null); // segment
        tap(212, 390, null); // page
        tap(180, 456, null); // apply
        tap(180, 550, "calendar");
        tap(180, 244, "day");
        tap(180, 502, "wheel");
        snapshot("wheel");
        tap(180, 550, "editor");
        tap(238, 143, "duration");
        snapshot("duration");
        tap(180, 550, "passes");
        tap(180, 100, null);
        tap(180, 163, null);
        tap(180, 226, null);
        command("shell", "input", "swipe", "360", "570", "360", "1140", "500");
        awaitScreen("refreshed");
        tap(180, 550, "swift-options");
    }

    void testSwiftUIControls() throws Exception {
        snapshot("swift-options");
        tap(300, 128, "swift-toggle");
        tap(278, 192, "swift-picker");
        tap(310, 256, "swift-stepper");
        tap(250, 320, "swift-slider");
        tap(180, 384, "swift-menu");
        tap(80, 448, "swift-details");
        tap(180, 512, "swift-calendar");
        tap(180, 330, "swift-editing");
        tap(180, 128, "swift-edited");
        tap(180, 192, "swift-renamed");
        tap(180, 512, "studios");
    }

    void testControllerStacks() throws Exception {
        snapshot("studios");
        tap(160, 98, "searching");
        // A key event, then a delete once it's typed: sent together, the delete can come first.
        command("shell", "input", "keyevent", "KEYCODE_Z");
        awaitScreen("search-typed");
        command("shell", "input", "keyevent", "KEYCODE_DEL");
        command("shell", "input", "text", "ochre");
        awaitScreen("filtered");
        tap(325, 50, "search-dismissed");
        stableFrame();
        tap(180, 160, "studio-detail");
        snapshot("studio-detail");
        tap(270, 579, "visits");
        snapshot("visits");
        tap(180, 198, "visit-pass");
        snapshot("visit-pass");
        command("shell", "input", "keyevent", "KEYCODE_BACK");
        awaitScreen("visit-return");
        compare("visits", "visit-return", stableFrame());
        tap(90, 579, "studio-restored");
        tap(25, 48, "directory-return");
        compare("studios", "directory-return", stableFrame());
        tap(326, 48, "feed");
    }

    /// A feed of pages with a paging carousel, a filters sheet, a studio page with sticky tabs, and a booking sheet.
    void testWorkshopJourneys() throws Exception {
        snapshot("feed");
        swipe(300, 240, 60, 240, 300, "feed-carousel");
        snapshot("feed-carousel");
        tap(203, 354, "feed-ceramics");
        snapshot("feed-ceramics");
        tap(186, 102, "feed-week");
        snapshot("feed-week");
        swipe(40, 450, 320, 450, 300, "feed-swiped-back");
        compare("feed-ceramics", "feed-swiped-back", stableFrame());
        swipe(320, 450, 40, 450, 300, "feed-swiped");
        swipe(180, 200, 180, 480, 600, "feed-refreshed");
        snapshot("feed-refreshed");
        tap(73, 102, "feed-nearby");

        tap(290, 56, "filters");
        snapshot("filters");
        tap(180, 298, "filters-sort");
        tap(100, 486, "filters-craft");
        snapshot("filters-craft");
        swipe(180, 500, 180, 300, 400, null);
        // Let the list come to rest: a tap while it still moves stops it part way, with its indicator showing.
        stableFrame();
        tap(100, 502, "filters-expanded");
        snapshot("filters-expanded");
        tap(290, 208, "filters-cleared");
        tap(180, 100, "filters-cancelled");
        compare("feed-ceramics", "filters-cancelled", stableFrame());
        tap(290, 56, "filters");
        tap(180, 298, "filters-sort");
        tap(100, 486, "filters-craft");
        tap(180, 558, "feed-filtered");

        tap(180, 240, "profile");
        snapshot("profile");
        // Slow enough that the page comes to rest where the finger lifts, then settles on the nearest section.
        swipe(180, 450, 180, 150, 1500, "profile-scrolled");
        snapshot("profile-scrolled");
        tap(289, 98, "profile-reviews");
        tap(70, 98, "profile-times");
        tap(330, 180, "profile-slot");
        snapshot("profile-slot");

        tap(180, 554, "booking-sheet");
        snapshot("booking-sheet");
        tap(198, 338, "booking-guests");
        tap(262, 479, "booking-time");
        swipe(180, 250, 180, 620, 400, "booking-dismissed");
        compare("profile-slot", "booking-dismissed", stableFrame());
        tap(180, 554, "booking-sheet");
        compare("booking-sheet", "booking-reopened", stableFrame());
        // Confirming books, then the journey hands the window to the next screen.
        tap(180, 570, null);
        awaitScreens("booked", "browse");
    }

    static Set<String> hierarchy(Map<String, String> parents, String root) {
        var types = new TreeSet<>(Set.of(root));
        int count;
        do {
            count = types.size();
            parents.forEach((type, parent) -> { if (types.contains(parent)) types.add(type); });
        } while (count != types.size());
        return types;
    }

    void verifyCoverage() throws IOException {
        var missing = new TreeSet<>(List.of("Scheduled reminder", "Foreground reminder payload",
                "Unplugged battery sample", "Missing battery extras",
                "Focus before loading", "Focus after attaching", "Battery refresh",
                "Battery monitor reading", "No focused editor", "Accessible text edit", "Invalid latitude callback",
                "Browser default policy", "Incomplete browser events", "Browser request defaults",
                "Late call events ignored", "Audio device callbacks", "Voice catalog change", "Media library callback", "Picture in Picture transitions",
                "Rejected attachment composer", "Network observer order and removal", "Duplicate network paths coalesce",
                "Scheduled foreground notification", "Foreground notification delivery", "Notification action response",
                "Security.PermanentKey", "Invalid discovery attributes", "Security.Keystore", "Security.PKCS12",
                "CryptoKit.CompactReference", "CryptoKit.Signing", "CryptoKit.KeyAgreement",
                "os", "UIKitFoundationShims", "CoreGraphics", "QuartzCore",
            "CoreData", "CoreText", "LinkPresentation", "Symbols", "DeveloperToolsSupport", "UniformTypeIdentifiers"));
        // Include indirect subclasses and generic controllers such as UIHostingController<Content: View>.
        var parents = new HashMap<String, String>();
        var implemented = new HashSet<String>();
        var declaration = Pattern.compile("\\b(?:open|public)\\s+(?:final\\s+)?class\\s+(\\w+)(?:<[^>{}]+>)?\\s*:\\s*(\\w+)");
        try (var paths = Files.walk(Path.of("Sources"))) {
            for (var path : paths.filter(p -> p.toString().endsWith(".swift")).toList()) {
                var match = declaration.matcher(Files.readString(path));
                while (match.find()) {
                    parents.put(match.group(1), match.group(2));
                    if (!path.toString().contains("/Generated/")) implemented.add(match.group(1));
                }
            }
        }
        var controls = hierarchy(parents, "UIControl");
        missing.addAll(controls);
        var controllers = hierarchy(parents, "UIViewController");
        controllers.retainAll(implemented);
        for (var type : controllers) {
            if (!passed.contains(type)) missing.add("Controllers." + type);
        }
        missing.addAll(List.of("Feed.Pages", "Feed.DiffableSections", "Feed.GroupPaging", "Feed.ChipFilters",
                               "Feed.PillSelectsPage", "Feed.EmptyState", "Feed.SwipeFollowsPills", "Feed.PageKeepsState",
                               "Filters.StartsEmpty", "Filters.SortCounts", "Filters.CraftCounts", "Filters.ExpandBySnapshot",
                               "Filters.ClearAll", "Filters.DimmingDismiss", "Filters.Applied", "UIPresentationController",
                               "Profile.ChildStack", "Profile.BarHidden", "Profile.StickyTabs", "Profile.TabFollowsScroll",
                               "Profile.AnchorTabs", "Profile.SlotCentered", "UISheetPresentationController",
                               "Booking.OpensOnChosenTime", "Booking.GuestChips", "Booking.PickerRow", "Booking.DragDismiss",
                               "Booking.Confirmed"));
        missing.addAll(List.of("UISearchResultsUpdating", "UITabBar", "UIBarButtonItem", "UINavigationBar",
                               "UIKit.AndroidBack", "UIKit.HiddenBottomBar"));
        missing.addAll(List.of("Android input connection edits", "Android accessibility button activation",
                               "Picker cancellation callbacks", "Virtual list scroll direction", "Virtual text replacement", "Virtual custom action",
                               "File provider round trip", "Unavailable document chooser", "Unavailable share sheet",
                               "Cancelled external camera", "WebKit current page",
                               "Named bundle models", "Conflicting bundle models", "Loopback TLS stream", "Closed TLS stream",
                               "PKCS12 identity and chain", "Rejected identity password", "Insert identity",
                               "Duplicate identity", "Find imported identity", "Delete imported identity",
                               "Texture rows flipped=false", "Texture rows flipped=true", "Cleared texture", "Disabled haptic feedback",
                               "WebKit scheme responses", "WebKit dialog callbacks", "WebKit script message"));
        missing.addAll(List.of("UICalendarView", "UIPickerView", "UIProgressView", "UIActivityIndicatorView",
                               "UISearchBar", "UITextView"));
        for (String area : List.of("Layout", "Animation", "Menus", "Gestures", "Accessibility", "Table", "Scrolling",
                                   "Collection", "TextKit1", "TextKit2", "Drawing", "Printing", "Documents", "Sharing",
                                   "DragDrop", "Navigation", "Containers", "Presentation", "Media", "Notifications", "Web")) {
            missing.add("UIKit." + area);
        }
        for (String control : List.of("Button", "Toggle", "Picker", "Stepper", "Slider", "Menu", "DisclosureGroup",
                "EditButton", "RenameButton", "MultiDatePicker", "Form", "TextField", "SecureField", "TextEditor",
                "DatePicker", "ColorPicker", "GroupBox", "LabeledContent", "Gauge", "ProgressView", "Label", "ControlGroup",
                "Link", "ShareLink", "ContentUnavailableView", "List", "Section", "OutlineGroup", "Table")) {
            missing.add("SwiftUI." + control);
        }
        var products = Pattern.compile("\\.library\\s*\\(\\s*name:\\s*\"([^\"]+)\"")
            .matcher(Files.readString(Path.of("Package.swift")));
        if (!products.find()) throw new AssertionError("No library products found in Package.swift");
        do { missing.add(products.group(1)); } while (products.find());
        missing.removeAll(passed);
        if (!missing.isEmpty()) throw new AssertionError("Missing emulator checks for " + missing);
        System.out.printf("Checked %d control types and %d implemented controller types%n", controls.size(), controllers.size());
    }

    void setDebugProperty(String key, String value) throws Exception {
        // adb shell joins the arguments, so keep the empty value quoted for the remote shell.
        if (!value.matches("[a-zA-Z0-9_.-]*")) throw new IOException("Unexpected debug property " + key);
        if (!originalProperties.containsKey(key)) {
            String original = text("shell", "getprop", key);
            if (!original.matches("[a-zA-Z0-9_.-]*")) throw new IOException("Unexpected debug property " + key);
            originalProperties.put(key, original);
        }
        command("shell", "setprop", key, value.isEmpty() ? "''" : value);
    }

    void testRendererRecovery() throws Exception {
        String loss = "debug.uikit.vulkan.fail_after", skip = "debug.uikit.vulkan.skip_every";
        String oldLoss = text("shell", "getprop", loss), oldSkip = text("shell", "getprop", skip);
        boolean silentInput = "1".equals(System.getenv("ANDROIDKIT_SILENT_INPUT"));
        try {
            setDebugProperty(loss, "1");
            setDebugProperty(skip, "2");
            boolean isolated = "1".equals(System.getenv("ANDROIDKIT_ISOLATED_CLIPBOARD"));
            if (silentInput) {
                audioGranted = true;
                command("shell", "pm", "grant", APP, "android.permission.RECORD_AUDIO");
            }
            command("shell", "am", "start", "-W", "-S", "-n", APP + "/.TestActivity", "-d", "fixture://renderer",
                    "--ez", "silentInput", Boolean.toString(silentInput),
                    "--ez", "isolatedClipboard", Boolean.toString(isolated));
            pid = text("shell", "pidof", "-s", APP);
            events = 0;
            suiteLog = "recovery.log";
            awaitScreen("recovery");
            if (silentInput && !passed.containsAll(List.of("Input tap timeline", "Timed recording", "Recorder write error"))) {
                throw new AssertionError("Missing audio input callbacks");
            }
            if (isolated && !passed.contains("Isolated clipboard round trip")) {
                throw new AssertionError("Expected an empty, isolated emulator clipboard with the activity focused");
            }
            if (!passed.containsAll(List.of("Security.Restore", "Security.Remove", "Background connectivity service",
                    "Panel window transfer",
                    "Calendar metadata", "Calendar cursor", "Calendar occurrence filter",
                    "Event insert", "All day event update", "Event deletion", "Local calendar insert", "Local calendar changes",
                    "Contact group insert", "Contact group changes", "Contact containers", "Contact lookup", "Contact membership",
                    "Library sort and dates", "Library orientation and album", "Cancelled editors",
                    "Single contact without directory access"))) {
                throw new AssertionError("Missing restart, provider or editor checks");
            }
            checkPanel(0xff0000, 0x0000ff);
            tap(180, 320, "expanded");
            checkPanel(0xff0000, 0xff0000);
            tap(180, 320, "recovered");
            checkPanel(0x0000ff, 0x0000ff);
            String log = text("logcat", "-d", "--pid=" + pid, "-v", "raw", "-s", "UIKit:I");
            Files.writeString(OUTPUT.resolve("recovery-platform.log"), log);
            verifyValidation(log);
            if (!log.contains("simulated device loss") || !log.contains("switching to software rendering")) {
                throw new AssertionError("Expected simulated Vulkan failure and software recovery");
            }
            // Resize the software surface too. The previously removed TextureView
            // must not reappear when Android changes the native window.
            int shorter = HEIGHT - 120;
            try {
                command("shell", "wm", "size", WIDTH + "x" + shorter);
                var resized = stableFrame(shorter);
                if ((resized.getRGB(WIDTH / 2, shorter / 2) & 0xffffff) != 0x0000ff) {
                    throw new AssertionError("Software surface lost its content on resize");
                }
            } finally {
                command("shell", "wm", "size", WIDTH + "x" + HEIGHT);
            }
            checkPanel(0x0000ff, 0x0000ff);
            testActivityDiscard();
            testReattachment();
            finishActivity("recovery");
        } finally {
            try {
                if (silentInput) {
                    command("shell", "pm", "revoke", APP, "android.permission.RECORD_AUDIO");
                    audioGranted = false;
                }
            } finally {
                try { setDebugProperty(skip, oldSkip); }
                finally { setDebugProperty(loss, oldLoss); }
            }
        }
    }

    void checkBackdrop() throws Exception {
        BufferedImage frame = stableFrame();
        int x = frame.getWidth() / 2, y = frame.getHeight() / 2;
        int dark = frame.getRGB(x - 180, y) & 255;
        int light = frame.getRGB(x + 180, y) & 255;
        int before = frame.getRGB(x - 3, y) & 255;
        int after = frame.getRGB(x + 3, y) & 255;
        if (dark < 10 || light - dark < 80 || before < dark + 12 || after > light - 12 || before > after + 2) {
            throw new AssertionError("Backdrop luminance " + List.of(dark, before, after, light));
        }
        System.out.println("Backdrop luminance " + List.of(dark, before, after, light));
    }

    // Launches the test app afresh with a fixture URL and follows the new process's log.
    void launchFixture(String url) throws Exception {
        System.out.println(text("shell", "am", "start", "-W", "-n", APP + "/.TestActivity", "-d", url));
        long end = System.nanoTime() + TimeUnit.SECONDS.toNanos(30);
        do {
            pid = text("shell", "pidof", "-s", APP);
            if (!pid.isEmpty()) break;
            Thread.sleep(200);
        } while (System.nanoTime() < end);
        events = 0;
    }

    // The system ends the app while it's in the background; the next launch restores what the user had chosen.
    void testProcessRestore() throws Exception {
        command("shell", "am", "force-stop", APP);
        suiteLog = "restore.log";
        launchFixture("fixture://restore?step=pick");
        awaitScreen("restore-fresh");
        tap(280, 140, "restore-picked");
        command("shell", "input", "keyevent", "KEYCODE_HOME");
        awaitScreen("restore-saved");
        // `am kill` ends only a process in the background, as Android does to reclaim memory.
        command("shell", "am", "kill", APP);
        long end = System.nanoTime() + TimeUnit.SECONDS.toNanos(15);
        // pidof exits with 1 once there's no such process.
        while (!text("shell", "pidof -s " + APP + " || true").isEmpty()) {
            if (System.nanoTime() > end) throw new AssertionError("The app kept running in the background");
            Thread.sleep(200);
        }
        launchFixture("fixture://restore?step=check");
        awaitScreen("restore-restored");
        if (!passed.contains("Restore.AfterProcessDeath")) throw new AssertionError("State restoration wasn't checked");
        command("shell", "am", "force-stop", APP);
    }

    // The same app under the device settings an iOS app must follow: a right-to-left language, dark mode and the
    // largest text. Each is switched on through adb, checked in the app, screenshotted and switched back.
    void runEnvironments() throws Exception {
        if (!text("shell", "getprop", "ro.kernel.qemu").equals("1")) throw new IllegalStateException("Use an Android emulator");
        command("logcat", "-G", "16M");
        Runtime.getRuntime().addShutdownHook(new Thread(this::restoreDevice));
        System.out.println(text("install", "-r", "build/EmulatorTests.apk"));
        if (!text("shell", "pm", "clear", APP).equals("Success")) throw new IOException("Could not reset test app state");
        originalSize = override("size");
        originalDensity = override("density");
        try {
            command("shell", "wm", "size", WIDTH + "x" + HEIGHT);
            command("shell", "wm", "density", "320");
            command("shell", "input", "keyevent", "KEYCODE_WAKEUP");
            command("shell", "wm", "dismiss-keyguard");
            String fontScale = text("shell", "settings", "get", "system", "font_scale");
            String[][] variants = {
                {"rtl", "shell cmd locale set-app-locales " + APP + " --locales ar-EG", "shell cmd locale set-app-locales " + APP + " --locales en-US"},
                {"dark", "shell cmd uimode night yes", "shell cmd uimode night no"},
                {"large", "shell settings put system font_scale 2.0",
                 "shell settings put system font_scale " + (fontScale.equals("null") || fontScale.isEmpty() ? "1.0" : fontScale)},
            };
            for (String[] variant : variants) {
                command("shell", "am", "force-stop", APP);
                command(variant[1].split(" "));
                try {
                    command("logcat", "-c");
                    suiteLog = "environment-" + variant[0] + ".log";
                    launchFixture("fixture://environment?variant=" + variant[0]);
                    awaitScreen("environment-" + variant[0]);
                    ImageIO.write(stableFrame(), "png", OUTPUT.resolve("environment-" + variant[0] + ".png").toFile());
                } finally {
                    command(variant[2].split(" "));
                }
            }
            System.out.println("Passed " + passed.size() + " environment checks: " + passed);
        } catch (Exception | AssertionError error) {
            Files.write(OUTPUT.resolve("failure.png"), command("exec-out", "screencap", "-p"));
            throw error;
        } finally {
            restoreDevice();
        }
    }

    // Keep the process and its UIKit tree alive between two activities.
    void testActivityDiscard() throws Exception {
        command("shell", "am", "start", "-W", "--activity-single-top", "-n", APP + "/.TestActivity",
                "-d", "fixture://discard");
        awaitScreen("detached");
        command("shell", "am", "start", "-W", "-n", APP + "/.TestActivity", "-d", "fixture://restore");
        checkPanel(0x0000ff, 0x0000ff);
        readEvents();
    }

    void testReattachment() throws Exception {
        String renderer = "debug.uikit.renderer", timing = "debug.uikit.frametimes";
        String oldRenderer = text("shell", "getprop", renderer), oldTiming = text("shell", "getprop", timing);
        try {
            setDebugProperty(renderer, "software");
            setDebugProperty(timing, "1");
            command("shell", "am", "start", "-W", "--activity-single-top", "-n", APP + "/.TestActivity",
                    "-d", "fixture://recreate");
            awaitScreen("reattached");
            checkPanel(0x0000ff, 0x0000ff);
            // Keep the previous activity alive while a second one acquires the
            // input queue and surface. The process and UIKit view must survive.
            command("shell", "am", "start", "-W", "--activity-multiple-task", "-n", APP + "/.TestActivity",
                    "-d", "fixture://overlap");
            awaitScreen("overlapping");
            checkPanel(0x0000ff, 0x0000ff);
            tap(180, 320, "resumed");
            checkPanel(0x00ff00, 0x00ff00);
            command("shell", "am", "start", "-W", "--activity-single-top", "-n", APP + "/.TestActivity",
                    "-d", "fixture://repeat");
            command("shell", "input", "keyevent", "KEYCODE_F1");
            awaitScreen("keyboard");
            if (text("shell", "cmd", "input", "help").contains("VSCROLL")) {
                command("shell", "input", "mouse", "scroll", "300", "500", "--axis", "VSCROLL,-3");
                checkPanel(0x0000ff, 0x0000ff);
                command("shell", "input", "mouse", "scroll", "300", "500", "--axis", "VSCROLL,3");
                checkPanel(0x00ff00, 0x00ff00);
                System.out.println("Verified mouse wheel scrolling in both directions");
            }
            String log = text("logcat", "-d", "--pid=" + pid, "-v", "raw", "-s", "UIKit:I");
            if (!log.contains("Attaching to a recreated activity") || !log.contains("Software frame:")) {
                throw new AssertionError("Expected the replacement activity to render in the same process");
            }
        } finally {
            try { setDebugProperty(timing, oldTiming); }
            finally { setDebugProperty(renderer, oldRenderer); }
        }
    }

    void checkPanel(int center, int edge) throws Exception {
        // TextureView and the software renderer present independently.
        long end = System.nanoTime() + TimeUnit.SECONDS.toNanos(15);
        int inside, outside;
        do {
            var frame = stableFrame();
            inside = frame.getRGB(frame.getWidth() / 2, frame.getHeight() / 2) & 0xffffff;
            outside = frame.getRGB(64, frame.getHeight() / 2) & 0xffffff;
            if (inside == center && outside == edge) return;
        } while (System.nanoTime() < end);
        throw new AssertionError("Unexpected panel colors " + Integer.toHexString(inside) + ", " + Integer.toHexString(outside));
    }

    void finishActivity(String name) throws Exception {
        // Back at the root moves the task to the background just like Home.
        command("shell", "input", "keyevent", name.equals("recovery") ? "KEYCODE_BACK" : "KEYCODE_HOME");
        long end = System.nanoTime() + TimeUnit.SECONDS.toNanos(15);
        do {
            String log = text("logcat", "-d", "--pid=" + pid, "-v", "raw", "-s", "EmulatorTests:I", "UIKit:I");
            if (log.contains("The activity finished: ending the process")
                    && (log.contains("[suite] coverage saved") || log.contains("[suite] FAIL"))) {
                Files.writeString(OUTPUT.resolve(name + "-shutdown.log"), log);
                if (name.equals("activity") && !log.contains("Permission lookup blocked by test policy")) {
                    throw new AssertionError("The simulated permission lookup failure did not reach JNI");
                }
                if (!log.contains("[suite] PASS GLKit background") || log.contains("[suite] FAIL")) {
                    throw new AssertionError("Activity did not save its counters before exit");
                }
                byte[] profile = command("exec-out", "run-as", APP, "cat", "cache/activity.profraw");
                if (profile.length < 128) throw new AssertionError("Missing " + name + " coverage file");
                Files.write(OUTPUT.resolve(name + ".profraw"), profile);
                return;
            }
            Thread.sleep(150);
        } while (System.nanoTime() < end);
        throw new AssertionError("Activity did not terminate after leaving the final screen");
    }

    void readEvents() throws Exception {
        String log = text("logcat", "-d", "--pid=" + pid, "-v", "raw", "-s", "EmulatorTests:I");
        Files.writeString(OUTPUT.resolve(suiteLog), log);
        var lines = log.lines().filter(line -> line.startsWith("[suite] ")).toList();
        while (events < lines.size()) {
            String message = lines.get(events++).substring(8);
            System.out.println(message);
            if (message.startsWith("FAIL")) throw new AssertionError(message);
            if (message.startsWith("PASS ")) passed.add(message.substring(5));
            if (message.startsWith("screen ")) screens.add(message.substring(7));
        }
        if (!pid.equals(text("shell", "pidof", "-s", APP))) throw new AssertionError("App restarted");
    }

    void awaitScreen(String expected) throws Exception {
        int previous = screens.size();
        long end = System.nanoTime() + TimeUnit.SECONDS.toNanos(previous == 0 ? 90 : 15);
        do {
            readEvents();
            if (screens.size() > previous) {
                if (screens.size() == previous + 1 && screens.get(previous).equals(expected)) return;
                throw new AssertionError("Expected " + expected + ", saw " + screens);
            }
            Thread.sleep(150);
        } while (System.nanoTime() < end);
        throw new AssertionError("Timed out waiting for " + expected);
    }

    void swipe(int x1, int y1, int x2, int y2, int milliseconds, String expected) throws Exception {
        command("shell", "input", "swipe", Integer.toString(x1 * 2), Integer.toString(y1 * 2), Integer.toString(x2 * 2),
                Integer.toString(y2 * 2), Integer.toString(milliseconds));
        if (expected != null) awaitScreen(expected);
    }

    void awaitScreens(String... expected) throws Exception {
        int previous = screens.size();
        var wanted = List.of(expected);
        long end = System.nanoTime() + TimeUnit.SECONDS.toNanos(15);
        do {
            readEvents();
            var seen = screens.subList(previous, screens.size());
            if (!wanted.subList(0, Math.min(seen.size(), wanted.size())).equals(seen.subList(0, Math.min(seen.size(), wanted.size())))
                    || seen.size() > wanted.size()) {
                throw new AssertionError("Expected " + wanted + ", saw " + seen);
            }
            if (seen.size() == wanted.size()) return;
            Thread.sleep(150);
        } while (System.nanoTime() < end);
        throw new AssertionError("Timed out waiting for " + wanted);
    }

    void tap(int x, int y, String expected) throws Exception {
        command("shell", "input", "tap", Integer.toString(x * 2), Integer.toString(y * 2));
        if (expected != null) awaitScreen(expected);
    }

    BufferedImage stableFrame() throws Exception {
        return stableFrame(HEIGHT);
    }

    BufferedImage stableFrame(int height) throws Exception {
        // A UIKit state change precedes presentation. Wait for matching consecutive frames, excluding system bars.
        int[] previous = null;
        long end = System.nanoTime() + TimeUnit.SECONDS.toNanos(15);
        do {
            Thread.sleep(250);
            var full = ImageIO.read(new ByteArrayInputStream(command("exec-out", "screencap", "-p")));
            if (full.getWidth() != WIDTH || full.getHeight() != height) {
                previous = null;
                continue;
            }
            var frame = full.getSubimage(0, 64, WIDTH, height - 64 - 96);
            var rgb = pixels(frame);
            if (Arrays.equals(previous, rgb)) return frame;
            previous = rgb;
        } while (System.nanoTime() < end);
        throw new AssertionError("Screen did not settle at " + WIDTH + "x" + height);
    }

    static int[] pixels(BufferedImage image) {
        return image.getRGB(0, 0, image.getWidth(), image.getHeight(), null, 0, image.getWidth());
    }

    void snapshot(String name) throws Exception {
        var frame = stableFrame();
        if (record) {
            String file = name + ".png";
            ImageIO.write(frame, "png", OUTPUT.resolve(file).toFile());
            recorded.add(file);
        } else {
            compare(name, name, frame);
        }
    }

    void compare(String name, String step, BufferedImage actual) throws IOException {
        ImageIO.write(actual, "png", OUTPUT.resolve(step + ".png").toFile());
        if (!snapshots) {
            System.out.printf("%s: saved, not compared%n", step);
            return;
        }
        Path diff = OUTPUT.resolve(step + "-diff.png");
        Files.deleteIfExists(diff);
        var expected = ImageIO.read((record ? OUTPUT : GOLDENS).resolve(name + ".png").toFile());
        int width = actual.getWidth(), height = actual.getHeight();
        if (width != expected.getWidth() || height != expected.getHeight()) throw new AssertionError("Wrong baseline size");
        int[] a = pixels(actual), b = pixels(expected);
        int changed = 0;
        for (int i = 0; i < a.length; i++) {
            int difference = 0;
            for (int shift = 0; shift < 24; shift += 8) {
                difference = Math.max(difference, Math.abs(((a[i] >> shift) & 255) - ((b[i] >> shift) & 255)));
            }
            if (difference > 12) {
                changed++;
                a[i] = 0xffff00aa;
            }
        }
        System.out.printf("%s: %d of %d pixels differ%n", step, changed, a.length);
        if (changed > a.length / 1000) {
            actual.setRGB(0, 0, width, height, a, 0, width);
            ImageIO.write(actual, "png", diff.toFile());
            throw new AssertionError("Snapshot differs at " + step);
        }
    }
}
