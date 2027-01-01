package com.soumyamahunt.androidkit.play;

import android.app.Activity;
import android.content.Context;
import com.google.android.play.core.review.ReviewInfo;
import com.google.android.play.core.review.ReviewManager;
import com.google.android.play.core.review.ReviewManagerFactory;
import com.soumyamahunt.androidkit.PlayLibraries;
import org.json.JSONObject;

/**
 * StoreKit's review request on Google Play's In-App Review API ({@code com.google.android.play:review}). As on iOS,
 * Play decides whether the rating card shows; either way the flow ends with a success.
 */
public final class Review {
    private Review() {}

    public static boolean isAvailable(Context context) {
        return true;
    }

    /** Asks Play for a review flow and launches it over {@code activity}. */
    public static void request(Activity activity, long token, JSONObject arguments) {
        ReviewManager manager = ReviewManagerFactory.create(activity);
        manager.requestReviewFlow().addOnCompleteListener(request -> {
            if (!request.isSuccessful()) {
                PlayLibraries.fail(token, 0, String.valueOf(request.getException()));
                return;
            }
            ReviewInfo info = request.getResult();
            manager.launchReviewFlow(activity, info).addOnCompleteListener(flow -> {
                if (flow.isSuccessful()) {
                    PlayLibraries.succeed(token, new JSONObject());
                } else {
                    PlayLibraries.fail(token, 0, String.valueOf(flow.getException()));
                }
            });
        });
    }
}
