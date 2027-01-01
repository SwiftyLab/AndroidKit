package com.soumyamahunt.androidkit.play;

import android.app.Activity;
import android.content.Context;
import com.google.android.gms.tasks.Task;
import com.google.android.play.agesignals.AgeSignalsAccessRequest;
import com.google.android.play.agesignals.AgeSignalsException;
import com.google.android.play.agesignals.AgeSignalsManager;
import com.google.android.play.agesignals.AgeSignalsManagerFactory;
import com.google.android.play.agesignals.AgeSignalsRequest;
import com.google.android.play.agesignals.AgeSignalsResult;
import com.google.android.play.agesignals.ApplicableAgeFeaturesRequest;
import com.soumyamahunt.androidkit.PlayLibraries;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * DeclaredAgeRange on Google Play's Age Signals API ({@code com.google.android.play:age-signals}): the user's consent
 * to share ({@link #access}), their age range ({@link #check}) and the age features that apply to them
 * ({@link #features}).
 */
public final class AgeSignals {
    private AgeSignals() {}

    public static boolean isAvailable(Context context) {
        return true;
    }

    /** Asks the user, over {@code activity}, to share their age signals. Answers {@code {"status": AgeSignalsStatus}}. */
    public static void access(Activity activity, long token, JSONObject arguments) {
        AgeSignalsAccessRequest request = AgeSignalsAccessRequest.builder().setActivity(activity).build();
        answer(token, manager(activity).requestAgeSignalsAccess(request), result -> {
            JSONObject answer = new JSONObject();
            answer.put("status", result.ageSignalsStatus() == null ? 0 : result.ageSignalsStatus());
            return answer;
        });
    }

    /** The age range Play has for the user: {@code ageLower}, {@code ageUpper}, {@code source} (each may be missing). */
    public static void check(Activity activity, long token, JSONObject arguments) {
        answer(token, manager(activity).checkAgeSignals(AgeSignalsRequest.builder().build()), result -> {
            JSONObject answer = new JSONObject();
            put(answer, "ageLower", result.ageLower());
            put(answer, "ageUpper", result.ageUpper());
            put(answer, "source", result.ageRangeSource());
            put(answer, "significantChange", result.significantChangeStatus());
            return answer;
        });
    }

    /** The age features that apply to the user: {@code {"features": [ApplicableAgeFeature]}}. */
    public static void features(Activity activity, long token, JSONObject arguments) {
        answer(token, manager(activity).getApplicableAgeFeatures(ApplicableAgeFeaturesRequest.builder().build()), result -> {
            JSONArray features = new JSONArray();
            if (result.features() != null) for (Integer feature : result.features()) features.put(feature);
            JSONObject answer = new JSONObject();
            answer.put("features", features);
            return answer;
        });
    }

    private interface Encoder<T> {
        JSONObject encode(T result) throws JSONException;
    }

    private static AgeSignalsManager manager(Activity activity) {
        return AgeSignalsManagerFactory.create(activity.getApplicationContext());
    }

    private static void put(JSONObject object, String key, Integer value) throws JSONException {
        if (value != null) object.put(key, value.intValue());
    }

    private static <T> void answer(long token, Task<T> task, Encoder<T> encoder) {
        task.addOnCompleteListener(done -> {
            if (!done.isSuccessful()) {
                Exception error = done.getException();
                int code = error instanceof AgeSignalsException ? ((AgeSignalsException) error).getErrorCode() : 0;
                PlayLibraries.fail(token, code, String.valueOf(error));
                return;
            }
            try {
                PlayLibraries.succeed(token, encoder.encode(done.getResult()));
            } catch (JSONException | RuntimeException e) {
                PlayLibraries.fail(token, 0, e.toString());
            }
        });
    }
}
