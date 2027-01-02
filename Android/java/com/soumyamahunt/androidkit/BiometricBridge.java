package com.soumyamahunt.androidkit;

import android.app.Activity;
import android.app.KeyguardManager;
import android.content.Context;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.hardware.biometrics.BiometricManager;
import android.hardware.biometrics.BiometricPrompt;
import android.os.Build;
import android.os.CancellationSignal;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyPermanentlyInvalidatedException;
import android.security.keystore.KeyProperties;
import android.security.keystore.UserNotAuthenticatedException;
import java.security.InvalidKeyException;
import java.security.KeyStore;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;
import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;

/**
 * The system's authentication prompt for LocalAuthentication (AndroidJNIServices' BiometricPrompt.swift calls the
 * static methods): {@link BiometricPrompt} with the authenticators LocalAuthentication's policy asks for,
 * {@link BiometricManager#canAuthenticate(int)} for what the device can do, and {@link KeyguardManager} for whether
 * it has a screen lock. Android 11 (AndroidKit's minimum) and later, so every authenticator combination is
 * available.
 *
 * <p>Each {@link #authenticate} ends with one {@link #nativeResult}: its token, {@link #SUCCEEDED} or one of
 * BiometricPrompt's {@code BIOMETRIC_ERROR_*} codes, and for a success the
 * {@code AUTHENTICATION_RESULT_TYPE_*} of what the user used.
 */
public final class BiometricBridge {
    static final int SUCCEEDED = 0;
    /** The prompt couldn't be shown (no activity, or it threw). */
    static final int NOT_SHOWN = -1;
    /** The prompt's button was pressed: BiometricPrompt's {@code BIOMETRIC_ERROR_NEGATIVE_BUTTON}. */
    static final int NEGATIVE_BUTTON = 13;
    static final int SENSOR_FINGERPRINT = 1, SENSOR_FACE = 2, SENSOR_IRIS = 4;

    private static final String ENROLLMENT_KEY = "androidkit.localauthentication.enrollment";
    private static final String REUSE_KEY = "androidkit.localauthentication.reuse.";
    private static final String PREFERENCES = "androidkit.localauthentication";

    private static final Map<Long, CancellationSignal> inFlight = new HashMap<>();

    static native void nativeResult(long token, int code, int authenticationType);

    private BiometricBridge() {}

    /** {@link BiometricManager#canAuthenticate(int)}: 0 when the authenticators can be used, else its error. */
    public static int canAuthenticate(Context context, int authenticators) {
        BiometricManager manager = context.getSystemService(BiometricManager.class);
        if (manager == null) return BiometricManager.BIOMETRIC_ERROR_NO_HARDWARE;
        return manager.canAuthenticate(authenticators);
    }

    /** Whether the device has a PIN, pattern or password. */
    public static boolean isDeviceSecure(Context context) {
        KeyguardManager keyguard = context.getSystemService(KeyguardManager.class);
        return keyguard != null && keyguard.isDeviceSecure();
    }

    /** The biometric sensors the device has, as {@code SENSOR_*} bits. */
    public static int sensors(Context context) {
        PackageManager packages = context.getPackageManager();
        int sensors = 0;
        if (packages.hasSystemFeature(PackageManager.FEATURE_FINGERPRINT)) sensors |= SENSOR_FINGERPRINT;
        if (packages.hasSystemFeature(PackageManager.FEATURE_FACE)) sensors |= SENSOR_FACE;
        if (packages.hasSystemFeature(PackageManager.FEATURE_IRIS)) sensors |= SENSOR_IRIS;
        return sensors;
    }

    /**
     * A value that stays the same while the set of enrolled strong biometrics does, or null when none are
     * enrolled. Android doesn't list enrolments, so this keeps a Keystore key that Android invalidates when a
     * biometric is enrolled or all are removed, and a random identifier that's replaced with the key.
     */
    public static synchronized String enrollmentState(Context context) {
        if (canAuthenticate(context, BiometricManager.Authenticators.BIOMETRIC_STRONG) != BiometricManager.BIOMETRIC_SUCCESS) {
            return null;
        }
        SharedPreferences preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE);
        String saved = preferences.getString("enrollment", null);
        try {
            KeyStore store = KeyStore.getInstance("AndroidKeyStore");
            store.load(null);
            SecretKey key = (SecretKey) store.getKey(ENROLLMENT_KEY, null);
            boolean valid = false;
            if (key != null && saved != null) {
                try {
                    Cipher.getInstance("AES/GCM/NoPadding").init(Cipher.ENCRYPT_MODE, key);
                    valid = true;
                } catch (KeyPermanentlyInvalidatedException e) {
                    valid = false;
                } catch (UserNotAuthenticatedException e) {
                    valid = true;
                } catch (InvalidKeyException e) {
                    valid = false;
                }
            }
            if (valid) return saved;
            if (key != null) store.deleteEntry(ENROLLMENT_KEY);
            KeyGenerator generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore");
            generator.init(new KeyGenParameterSpec.Builder(ENROLLMENT_KEY, KeyProperties.PURPOSE_ENCRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setUserAuthenticationRequired(true)
                    .setUserAuthenticationParameters(1, KeyProperties.AUTH_BIOMETRIC_STRONG)
                    .setInvalidatedByBiometricEnrollment(true)
                    .build());
            generator.generateKey();
            String made = UUID.randomUUID().toString();
            preferences.edit().putString("enrollment", made).apply();
            return made;
        } catch (Exception e) {
            return null;
        }
    }

    /**
     * Checks the enrolment marker key while a biometric authentication has just happened, the only time the
     * Keystore says whether a new enrolment invalidated it (otherwise it only says the user isn't authenticated).
     * An invalidated key is deleted, so the next {@link #enrollmentState} makes a new key and value.
     */
    private static synchronized void recheckEnrollment() {
        try {
            KeyStore store = KeyStore.getInstance("AndroidKeyStore");
            store.load(null);
            SecretKey key = (SecretKey) store.getKey(ENROLLMENT_KEY, null);
            if (key == null) return;
            try {
                Cipher.getInstance("AES/GCM/NoPadding").init(Cipher.ENCRYPT_MODE, key);
            } catch (KeyPermanentlyInvalidatedException e) {
                store.deleteEntry(ENROLLMENT_KEY);
            } catch (UserNotAuthenticatedException e) {
                // Not a strong biometric after all: nothing to learn.
            }
        } catch (Exception e) {
            // The marker stays as it was.
        }
    }

    /**
     * Whether the user authenticated with a strong biometric (unlocking the device, or in any app's prompt) in the
     * last {@code seconds}. Android doesn't say when that was, but the Keystore does: a key that needs such an
     * authentication within {@code seconds} can be used only then.
     */
    public static synchronized boolean authenticatedRecently(Context context, int seconds) {
        if (seconds <= 0) return false;
        String alias = REUSE_KEY + seconds;
        try {
            KeyStore store = KeyStore.getInstance("AndroidKeyStore");
            store.load(null);
            SecretKey key = (SecretKey) store.getKey(alias, null);
            if (key == null) {
                KeyGenerator generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore");
                generator.init(new KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT)
                        .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                        .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                        .setUserAuthenticationRequired(true)
                        .setUserAuthenticationParameters(seconds, KeyProperties.AUTH_BIOMETRIC_STRONG)
                        .setInvalidatedByBiometricEnrollment(false)
                        .build());
                key = generator.generateKey();
            }
            try {
                Cipher.getInstance("AES/GCM/NoPadding").init(Cipher.ENCRYPT_MODE, key);
                return true;
            } catch (KeyPermanentlyInvalidatedException e) {
                store.deleteEntry(alias);
                return false;
            } catch (UserNotAuthenticatedException e) {
                return false;
            }
        } catch (Exception e) {
            return false;
        }
    }

    /**
     * Shows the prompt over {@code activity}, titled with the app's name when {@code title} is empty. {@code negative} is the button's title, which must be given unless
     * {@code authenticators} include {@code DEVICE_CREDENTIAL} (then there's no button). Any thread.
     */
    public static void authenticate(Activity activity, long token, String title, String subtitle, String negative,
                                    int authenticators) {
        activity.runOnUiThread(() -> show(activity, token, title, subtitle, negative, authenticators));
    }

    /** Dismisses the prompt of {@code token}, which then ends with {@code BIOMETRIC_ERROR_CANCELED}. Any thread. */
    public static void cancel(long token) {
        CancellationSignal signal;
        synchronized (inFlight) {
            signal = inFlight.get(token);
        }
        if (signal != null) signal.cancel();
    }

    private static void finish(long token, int code, int type) {
        synchronized (inFlight) {
            if (inFlight.remove(token) == null) return;
        }
        nativeResult(token, code, type);
    }

    private static void show(Activity activity, long token, String title, String subtitle, String negative,
                             int authenticators) {
        CancellationSignal signal = new CancellationSignal();
        synchronized (inFlight) {
            inFlight.put(token, signal);
        }
        try {
            boolean hasSubtitle = subtitle != null && !subtitle.isEmpty();
            CharSequence shownTitle = title;
            if (title == null || title.isEmpty()) {
                // Android 15 and later head the prompt with the app's icon and name already: there the reason is
                // the title, rather than the app's name a second time. Before, the app's name is the title.
                if (Build.VERSION.SDK_INT >= 35 && hasSubtitle) {
                    shownTitle = subtitle;
                    hasSubtitle = false;
                } else {
                    shownTitle = activity.getApplicationInfo().loadLabel(activity.getPackageManager());
                }
            }
            BiometricPrompt.Builder builder = new BiometricPrompt.Builder(activity)
                    .setTitle(shownTitle)
                    .setConfirmationRequired(false)
                    .setAllowedAuthenticators(authenticators);
            if (hasSubtitle) builder.setSubtitle(subtitle);
            if ((authenticators & BiometricManager.Authenticators.DEVICE_CREDENTIAL) == 0) {
                builder.setNegativeButton(negative == null || negative.isEmpty() ? "Cancel" : negative,
                        activity.getMainExecutor(),
                        (dialog, which) -> finish(token, NEGATIVE_BUTTON, 0));
            }
            builder.build().authenticate(signal, activity.getMainExecutor(), new BiometricPrompt.AuthenticationCallback() {
                @Override public void onAuthenticationSucceeded(BiometricPrompt.AuthenticationResult result) {
                    if (result.getAuthenticationType() == BiometricPrompt.AUTHENTICATION_RESULT_TYPE_BIOMETRIC) {
                        recheckEnrollment();
                    }
                    finish(token, SUCCEEDED, result.getAuthenticationType());
                }
                @Override public void onAuthenticationError(int code, CharSequence message) {
                    finish(token, code, 0);
                }
            });
        } catch (RuntimeException e) {
            finish(token, NOT_SHOWN, 0);
        }
    }
}
