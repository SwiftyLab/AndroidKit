package com.soumyamahunt.androidkit;

import android.app.Activity;
import android.credentials.CreateCredentialException;
import android.credentials.CreateCredentialRequest;
import android.credentials.CreateCredentialResponse;
import android.credentials.Credential;
import android.credentials.CredentialManager;
import android.credentials.CredentialOption;
import android.credentials.GetCredentialException;
import android.credentials.GetCredentialRequest;
import android.credentials.GetCredentialResponse;
import android.os.Build;
import android.os.Bundle;
import android.os.CancellationSignal;
import android.os.OutcomeReceiver;
import java.util.ArrayList;

/**
 * The system's password manager for Security's shared web credentials (AndroidJNIServices' Credentials.swift calls
 * the static methods): password credentials saved and picked with {@link CredentialManager}, Android 14 and later.
 * The bundles have the keys AndroidX's password credentials use, so any provider reads them.
 *
 * <p>Each request ends with one {@link #nativeResult}: its token, one of the outcomes below, and for {@link #OK}
 * the account and password (for {@link #FAILED} the message).
 */
public final class CredentialsBridge {
    static final int OK = 0, UNAVAILABLE = 1, CANCELED = 2, NO_CREDENTIAL = 3, FAILED = 4;
    static final String PASSWORD_TYPE = "android.credentials.TYPE_PASSWORD_CREDENTIAL";
    static final String KEY_ID = "androidx.credentials.BUNDLE_KEY_ID";
    static final String KEY_PASSWORD = "androidx.credentials.BUNDLE_KEY_PASSWORD";

    static native void nativeResult(long token, int outcome, String first, String second);

    private CredentialsBridge() {}

    /** Whether the device has a password manager for the app. */
    public static boolean isAvailable(Activity activity) {
        return Build.VERSION.SDK_INT >= 34 && Api34.manager(activity) != null;
    }

    /** Asks the user to save a password. */
    public static void save(Activity activity, long token, String account, String password) {
        if (!isAvailable(activity)) {
            nativeResult(token, UNAVAILABLE, null, null);
            return;
        }
        activity.runOnUiThread(() -> Api34.save(activity, token, account, password));
    }

    /** Asks the user to pick a saved password. */
    public static void request(Activity activity, long token) {
        if (!isAvailable(activity)) {
            nativeResult(token, UNAVAILABLE, null, null);
            return;
        }
        activity.runOnUiThread(() -> Api34.request(activity, token));
    }

    private static final class Api34 {
        static CredentialManager manager(Activity activity) {
            return activity.getSystemService(CredentialManager.class);
        }

        static void save(Activity activity, long token, String account, String password) {
            Bundle data = new Bundle();
            data.putString(KEY_ID, account);
            data.putString(KEY_PASSWORD, password);
            Bundle display = new Bundle();
            display.putCharSequence("androidx.credentials.BUNDLE_KEY_USER_ID", account);
            data.putBundle("androidx.credentials.BUNDLE_KEY_REQUEST_DISPLAY_INFO", display);
            Bundle query = new Bundle();
            query.putBundle("androidx.credentials.BUNDLE_KEY_REQUEST_DISPLAY_INFO", display);
            CreateCredentialRequest request = new CreateCredentialRequest.Builder(PASSWORD_TYPE, data, query)
                    .setIsSystemProviderRequired(false)
                    .setAlwaysSendAppInfoToProvider(true)
                    .build();
            try {
                manager(activity).createCredential(activity, request, new CancellationSignal(), activity.getMainExecutor(),
                        new OutcomeReceiver<CreateCredentialResponse, CreateCredentialException>() {
                            @Override public void onResult(CreateCredentialResponse response) {
                                nativeResult(token, OK, account, password);
                            }
                            @Override public void onError(CreateCredentialException error) {
                                String type = error.getType();
                                if (CreateCredentialException.TYPE_USER_CANCELED.equals(type)) nativeResult(token, CANCELED, null, null);
                                else if (CreateCredentialException.TYPE_NO_CREATE_OPTIONS.equals(type)) nativeResult(token, UNAVAILABLE, null, null);
                                else nativeResult(token, FAILED, String.valueOf(error.getMessage()), null);
                            }
                        });
            } catch (RuntimeException e) {
                nativeResult(token, FAILED, String.valueOf(e.getMessage()), null);
            }
        }

        static void request(Activity activity, long token) {
            Bundle data = new Bundle();
            data.putStringArrayList("androidx.credentials.BUNDLE_KEY_ALLOWED_USER_IDS", new ArrayList<>());
            data.putBoolean("androidx.credentials.BUNDLE_KEY_IS_AUTO_SELECT_ALLOWED", false);
            CredentialOption option = new CredentialOption.Builder(PASSWORD_TYPE, data, data)
                    .setIsSystemProviderRequired(false)
                    .build();
            GetCredentialRequest request = new GetCredentialRequest.Builder(new Bundle()).addCredentialOption(option).build();
            try {
                manager(activity).getCredential(activity, request, new CancellationSignal(), activity.getMainExecutor(),
                        new OutcomeReceiver<GetCredentialResponse, GetCredentialException>() {
                            @Override public void onResult(GetCredentialResponse response) {
                                Credential credential = response.getCredential();
                                Bundle found = credential.getData();
                                String account = found.getString(KEY_ID), password = found.getString(KEY_PASSWORD);
                                if (!PASSWORD_TYPE.equals(credential.getType()) || account == null || password == null) {
                                    nativeResult(token, NO_CREDENTIAL, null, null);
                                } else {
                                    nativeResult(token, OK, account, password);
                                }
                            }
                            @Override public void onError(GetCredentialException error) {
                                String type = error.getType();
                                if (GetCredentialException.TYPE_USER_CANCELED.equals(type)) nativeResult(token, CANCELED, null, null);
                                else if (GetCredentialException.TYPE_NO_CREDENTIAL.equals(type)) nativeResult(token, NO_CREDENTIAL, null, null);
                                else nativeResult(token, FAILED, String.valueOf(error.getMessage()), null);
                            }
                        });
            } catch (RuntimeException e) {
                nativeResult(token, FAILED, String.valueOf(e.getMessage()), null);
            }
        }
    }
}
