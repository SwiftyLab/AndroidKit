package com.soumyamahunt.androidkit.play;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import com.google.android.gms.common.ConnectionResult;
import com.google.android.gms.common.GoogleApiAvailability;
import com.google.android.gms.wallet.IsReadyToPayRequest;
import com.google.android.gms.wallet.PaymentsClient;
import com.soumyamahunt.androidkit.PlayLibraries;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * PassKit's payments on the Google Pay API ({@code com.google.android.gms:play-services-wallet}): whether the user
 * can pay ({@link #isReadyToPay}), and the payment sheet ({@link #pay}), which {@link PayActivity} shows. Requests
 * are Google Pay's JSON, built by PassKit's GooglePayPaymentProvider.
 */
public final class Wallet {
    private Wallet() {}

    /** Google Pay needs Google Play services on the device. */
    public static boolean isAvailable(Context context) {
        return GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(context) == ConnectionResult.SUCCESS;
    }

    static PaymentsClient client(Activity activity, int environment) {
        com.google.android.gms.wallet.Wallet.WalletOptions options =
            new com.google.android.gms.wallet.Wallet.WalletOptions.Builder().setEnvironment(environment).build();
        return com.google.android.gms.wallet.Wallet.getPaymentsClient(activity, options);
    }

    /** {@code {"request": IsReadyToPayRequest JSON, "environment": WalletConstants}}: answers {@code {"ready": bool}}. */
    public static void isReadyToPay(Activity activity, long token, JSONObject arguments) throws JSONException {
        IsReadyToPayRequest request = IsReadyToPayRequest.fromJson(arguments.getString("request"));
        client(activity, arguments.getInt("environment")).isReadyToPay(request).addOnCompleteListener(task -> {
            if (!task.isSuccessful()) {
                PlayLibraries.fail(token, 0, String.valueOf(task.getException()));
                return;
            }
            JSONObject answer = new JSONObject();
            try {
                answer.put("ready", Boolean.TRUE.equals(task.getResult()));
            } catch (JSONException e) {
                PlayLibraries.fail(token, 0, e.toString());
                return;
            }
            PlayLibraries.succeed(token, answer);
        });
    }

    /**
     * {@code {"request": PaymentDataRequest JSON, "environment": WalletConstants}}: shows Google Pay's sheet and
     * answers {@code {"paymentData": PaymentData JSON}}, or cancelled.
     */
    public static void pay(Activity activity, long token, JSONObject arguments) throws JSONException {
        Intent intent = new Intent(activity, PayActivity.class)
            .putExtra(PayActivity.TOKEN, token)
            .putExtra(PayActivity.REQUEST, arguments.getString("request"))
            .putExtra(PayActivity.ENVIRONMENT, arguments.getInt("environment"));
        activity.startActivity(intent);
    }
}
