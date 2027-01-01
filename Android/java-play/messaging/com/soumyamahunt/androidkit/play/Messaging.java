package com.soumyamahunt.androidkit.play;

import android.app.Activity;
import android.content.Context;
import com.google.firebase.FirebaseApp;
import com.google.firebase.messaging.FirebaseMessaging;
import com.soumyamahunt.androidkit.PlayLibraries;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * UserNotifications' remote notifications on Firebase Cloud Messaging ({@code com.google.firebase:firebase-messaging}):
 * the registration token ({@link #token}, {@link #deleteToken}); {@link PushService} reports messages and new tokens
 * as events. FCM needs the app's Firebase project (its {@code google-services.json} values as resources, or the
 * Google Services Gradle plugin).
 */
public final class Messaging {
    private Messaging() {}

    /** Whether the app has a Firebase project to register with. */
    public static boolean isAvailable(Context context) {
        try {
            return !FirebaseApp.getApps(context).isEmpty() || FirebaseApp.initializeApp(context) != null;
        } catch (RuntimeException e) {
            return false;
        }
    }

    /** The registration token: {@code {"token": ...}}. */
    public static void token(Activity activity, long token, JSONObject arguments) {
        FirebaseMessaging.getInstance().getToken().addOnCompleteListener(task -> {
            if (!task.isSuccessful()) {
                PlayLibraries.fail(token, 0, String.valueOf(task.getException()));
                return;
            }
            JSONObject answer = new JSONObject();
            try {
                answer.put("token", task.getResult());
            } catch (JSONException e) {
                PlayLibraries.fail(token, 0, e.toString());
                return;
            }
            PlayLibraries.succeed(token, answer);
        });
    }

    /** Deletes the token, so the app gets no more messages until it registers again. */
    public static void deleteToken(Activity activity, long token, JSONObject arguments) {
        FirebaseMessaging.getInstance().deleteToken().addOnCompleteListener(task -> {
            if (task.isSuccessful()) {
                PlayLibraries.succeed(token, new JSONObject());
            } else {
                PlayLibraries.fail(token, 0, String.valueOf(task.getException()));
            }
        });
    }
}
