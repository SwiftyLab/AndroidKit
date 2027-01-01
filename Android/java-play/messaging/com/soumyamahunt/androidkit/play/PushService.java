package com.soumyamahunt.androidkit.play;

import com.google.firebase.messaging.FirebaseMessagingService;
import com.google.firebase.messaging.RemoteMessage;
import com.soumyamahunt.androidkit.PlayLibraries;
import java.util.Map;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Hands FCM's messages and new tokens to Swift as the Messaging bridge's events: {@code {"type": "message", "data":
 * {...}, "notification": {...}, "messageID": ...}} and {@code {"type": "token", "token": ...}}.
 */
public final class PushService extends FirebaseMessagingService {
    @Override
    public void onMessageReceived(RemoteMessage message) {
        try {
            JSONObject data = new JSONObject();
            for (Map.Entry<String, String> entry : message.getData().entrySet()) data.put(entry.getKey(), entry.getValue());
            JSONObject event = new JSONObject();
            event.put("type", "message");
            event.put("data", data);
            if (message.getMessageId() != null) event.put("messageID", message.getMessageId());
            RemoteMessage.Notification notification = message.getNotification();
            if (notification != null) {
                JSONObject parts = new JSONObject();
                putIfPresent(parts, "title", notification.getTitle());
                putIfPresent(parts, "body", notification.getBody());
                putIfPresent(parts, "sound", notification.getSound());
                putIfPresent(parts, "tag", notification.getTag());
                putIfPresent(parts, "clickAction", notification.getClickAction());
                event.put("notification", parts);
            }
            PlayLibraries.event("Messaging", event);
        } catch (JSONException e) {
            // A message JSON can't hold is dropped.
        }
    }

    @Override
    public void onNewToken(String token) {
        try {
            JSONObject event = new JSONObject();
            event.put("type", "token");
            event.put("token", token);
            PlayLibraries.event("Messaging", event);
        } catch (JSONException e) {
            // Nothing to report.
        }
    }

    private static void putIfPresent(JSONObject object, String key, String value) throws JSONException {
        if (value != null) object.put(key, value);
    }
}
