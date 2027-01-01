package com.soumyamahunt.androidkit.play;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import com.google.android.gms.common.api.ResolvableApiException;
import com.google.android.gms.common.api.Status;
import com.google.android.gms.wallet.AutoResolveHelper;
import com.google.android.gms.wallet.PaymentData;
import com.google.android.gms.wallet.PaymentDataRequest;
import com.soumyamahunt.androidkit.PlayLibraries;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * A see-through activity that shows Google Pay's payment sheet and reports its result: {@code loadPaymentData}
 * fails with a resolution, which shows the sheet, and the sheet's result comes back to {@link #onActivityResult}.
 */
public final class PayActivity extends Activity {
    static final String TOKEN = "androidkit.pay.token";
    static final String REQUEST = "androidkit.pay.request";
    static final String ENVIRONMENT = "androidkit.pay.environment";
    private static final int SHEET = 0x5041;

    private long token;
    private boolean answered;

    @Override
    protected void onCreate(Bundle saved) {
        super.onCreate(saved);
        token = getIntent().getLongExtra(TOKEN, 0);
        if (saved != null) return;
        PaymentDataRequest request = PaymentDataRequest.fromJson(getIntent().getStringExtra(REQUEST));
        Wallet.client(this, getIntent().getIntExtra(ENVIRONMENT, 3)).loadPaymentData(request).addOnCompleteListener(task -> {
            if (task.isSuccessful()) {
                succeed(task.getResult());
                return;
            }
            Exception error = task.getException();
            if (error instanceof ResolvableApiException) {
                try {
                    ((ResolvableApiException) error).startResolutionForResult(this, SHEET);
                    return;
                } catch (android.content.IntentSender.SendIntentException e) {
                    error = e;
                }
            }
            answer(PlayLibraries.FAILED, PlayLibraries.failure(0, String.valueOf(error)));
        });
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode != SHEET) return;
        if (resultCode == RESULT_OK && data != null) {
            succeed(PaymentData.getFromIntent(data));
        } else if (resultCode == AutoResolveHelper.RESULT_ERROR) {
            Status status = AutoResolveHelper.getStatusFromIntent(data);
            answer(PlayLibraries.FAILED, PlayLibraries.failure(status == null ? 0 : status.getStatusCode(),
                                                              status == null ? "" : String.valueOf(status.getStatusMessage())));
        } else {
            answer(PlayLibraries.CANCELLED, "{}");
        }
    }

    @Override
    protected void onDestroy() {
        // Closed some other way (the back button, the process restarting the activity): the sheet is cancelled.
        if (isFinishing()) answer(PlayLibraries.CANCELLED, "{}");
        super.onDestroy();
    }

    private void succeed(PaymentData data) {
        if (data == null) {
            answer(PlayLibraries.FAILED, PlayLibraries.failure(0, "Google Pay returned no payment data"));
            return;
        }
        JSONObject answer = new JSONObject();
        try {
            answer.put("paymentData", data.toJson());
        } catch (JSONException e) {
            answer(PlayLibraries.FAILED, PlayLibraries.failure(0, e.toString()));
            return;
        }
        answer(PlayLibraries.SUCCEEDED, answer.toString());
    }

    private void answer(int code, String payload) {
        if (answered) return;
        answered = true;
        PlayLibraries.deliver(token, code, payload);
        finish();
    }
}
