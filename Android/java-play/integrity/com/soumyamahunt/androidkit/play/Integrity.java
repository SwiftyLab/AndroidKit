package com.soumyamahunt.androidkit.play;

import android.app.Activity;
import android.content.Context;
import com.google.android.play.core.integrity.IntegrityManagerFactory;
import com.google.android.play.core.integrity.IntegrityServiceException;
import com.google.android.play.core.integrity.IntegrityTokenRequest;
import com.soumyamahunt.androidkit.PlayLibraries;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * DeviceCheck's device tokens on the Play Integrity API ({@code com.google.android.play:integrity}): a classic
 * integrity token for a nonce, which the app's server decrypts and checks with Google.
 */
public final class Integrity {
    private Integrity() {}

    public static boolean isAvailable(Context context) {
        return true;
    }

    /**
     * An integrity token for {@code nonce} (web-safe base64), with {@code cloudProjectNumber} when the app gives
     * one (an app that isn't distributed through Play needs it). Answers {@code {"token": ...}}.
     */
    public static void token(Activity activity, long token, JSONObject arguments) throws JSONException {
        IntegrityTokenRequest.Builder request = IntegrityTokenRequest.builder().setNonce(arguments.getString("nonce"));
        if (arguments.has("cloudProjectNumber")) request.setCloudProjectNumber(arguments.getLong("cloudProjectNumber"));
        IntegrityManagerFactory.create(activity.getApplicationContext()).requestIntegrityToken(request.build())
            .addOnCompleteListener(task -> {
                if (task.isSuccessful()) {
                    JSONObject answer = new JSONObject();
                    try {
                        answer.put("token", task.getResult().token());
                    } catch (JSONException e) {
                        PlayLibraries.fail(token, 0, e.toString());
                        return;
                    }
                    PlayLibraries.succeed(token, answer);
                } else {
                    Exception error = task.getException();
                    int code = error instanceof IntegrityServiceException ? ((IntegrityServiceException) error).getErrorCode() : 0;
                    PlayLibraries.fail(token, code, String.valueOf(error));
                }
            });
    }
}
