package com.soumyamahunt.androidkit.play;

import android.app.Activity;
import android.content.Context;
import android.os.Build;
import android.os.CancellationSignal;
import androidx.credentials.Credential;
import androidx.credentials.CredentialManager;
import androidx.credentials.CredentialManagerCallback;
import androidx.credentials.DigitalCredential;
import androidx.credentials.GetCredentialRequest;
import androidx.credentials.GetCredentialResponse;
import androidx.credentials.GetDigitalCredentialOption;
import androidx.credentials.exceptions.GetCredentialCancellationException;
import androidx.credentials.exceptions.GetCredentialException;
import androidx.credentials.exceptions.GetCredentialInterruptedException;
import androidx.credentials.exceptions.GetCredentialUnsupportedException;
import androidx.credentials.exceptions.NoCredentialException;
import com.soumyamahunt.androidkit.PlayLibraries;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * PassKit's identity documents on Credential Manager's digital credentials ({@code androidx.credentials:credentials},
 * with {@code credentials-play-services-auth}): the system's picker asks the user to share a document from a wallet
 * app, as the W3C Digital Credentials API does in a browser. Requests and responses are that API's JSON, built and
 * read by PassKit's CredentialManagerIdentityProvider.
 */
public final class Credentials {
    /** Failure codes: no wallet has such a document, the device can't ask, or the request was interrupted. */
    static final int NO_CREDENTIAL = 1;
    static final int UNSUPPORTED = 2;
    static final int INTERRUPTED = 3;
    static final int OTHER = 4;

    /** The request that's running, for {@link #cancel}. */
    private static CancellationSignal running;

    private Credentials() {}

    /** Digital credentials need Android 9 or later. */
    public static boolean isAvailable(Context context) {
        return Build.VERSION.SDK_INT >= Build.VERSION_CODES.P;
    }

    /** {@code {"request": Digital Credentials API request JSON}}: answers {@code {"response": its response JSON}}. */
    public static void request(Activity activity, long token, JSONObject arguments) throws JSONException {
        GetDigitalCredentialOption option = new GetDigitalCredentialOption(arguments.getString("request"));
        GetCredentialRequest request = new GetCredentialRequest.Builder().addCredentialOption(option).build();
        CancellationSignal signal = new CancellationSignal();
        synchronized (Credentials.class) {
            running = signal;
        }
        CredentialManager.create(activity).getCredentialAsync(activity, request, signal, activity.getMainExecutor(),
            new CredentialManagerCallback<GetCredentialResponse, GetCredentialException>() {
                @Override
                public void onResult(GetCredentialResponse response) {
                    finished(signal);
                    Credential credential = response.getCredential();
                    if (!(credential instanceof DigitalCredential)) {
                        PlayLibraries.fail(token, OTHER, "not a digital credential: " + credential.getType());
                        return;
                    }
                    JSONObject answer = new JSONObject();
                    try {
                        answer.put("response", ((DigitalCredential) credential).getCredentialJson());
                    } catch (JSONException e) {
                        PlayLibraries.fail(token, OTHER, e.toString());
                        return;
                    }
                    PlayLibraries.succeed(token, answer);
                }

                @Override
                public void onError(GetCredentialException error) {
                    finished(signal);
                    String message = error.getErrorMessage() == null ? error.getType() : error.getErrorMessage().toString();
                    if (error instanceof GetCredentialCancellationException) {
                        PlayLibraries.deliver(token, PlayLibraries.CANCELLED, "{}");
                    } else if (error instanceof NoCredentialException) {
                        PlayLibraries.fail(token, NO_CREDENTIAL, message);
                    } else if (error instanceof GetCredentialUnsupportedException) {
                        PlayLibraries.fail(token, UNSUPPORTED, message);
                    } else if (error instanceof GetCredentialInterruptedException) {
                        PlayLibraries.fail(token, INTERRUPTED, message);
                    } else {
                        PlayLibraries.fail(token, OTHER, message);
                    }
                }
            });
    }

    /** Cancels the running request, which then answers cancelled. */
    public static void cancel(Activity activity, long token, JSONObject arguments) {
        CancellationSignal signal;
        synchronized (Credentials.class) {
            signal = running;
        }
        if (signal != null) signal.cancel();
        PlayLibraries.succeed(token, new JSONObject());
    }

    private static void finished(CancellationSignal signal) {
        synchronized (Credentials.class) {
            if (running == signal) running = null;
        }
    }
}
