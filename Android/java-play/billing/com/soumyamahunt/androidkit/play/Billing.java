package com.soumyamahunt.androidkit.play;

import android.app.Activity;
import android.content.Context;
import com.android.billingclient.api.AcknowledgePurchaseParams;
import com.android.billingclient.api.BillingClient;
import com.android.billingclient.api.BillingClientStateListener;
import com.android.billingclient.api.BillingFlowParams;
import com.android.billingclient.api.BillingResult;
import com.android.billingclient.api.ConsumeParams;
import com.android.billingclient.api.GetBillingConfigParams;
import com.android.billingclient.api.PendingPurchasesParams;
import com.android.billingclient.api.ProductDetails;
import com.android.billingclient.api.Purchase;
import com.android.billingclient.api.QueryProductDetailsParams;
import com.android.billingclient.api.QueryPurchasesParams;
import com.soumyamahunt.androidkit.PlayLibraries;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * StoreKit on Google Play Billing ({@code com.android.billingclient:billing}): product details, the purchase flow,
 * the user's purchases, acknowledging and consuming them, and the billing country. One client for the process,
 * connected on first use and again by the next call after Play disconnects it (the client's own reconnection retries
 * for a minute when Play refuses, so it isn't used). Purchases that come outside a purchase call (a pending one completing, one made in the Play
 * Store) are reported as {@code {"type": "purchases", "purchases": [...]}} events.
 */
public final class Billing {
    private static BillingClient client;
    /** Calls waiting for the client to connect: each call's token and what it runs then. */
    private static final Map<Long, Runnable> waiting = new LinkedHashMap<>();
    private static boolean connecting;
    /** The product details last fetched, by product ID, for the purchase flow. */
    private static final Map<String, ProductDetails> details = new HashMap<>();
    /** The purchase call waiting for the flow's result, or 0. */
    private static long purchasing;

    private Billing() {}

    public static boolean isAvailable(Context context) {
        return true;
    }

    /** {@code {"ids": [...]}}: answers {@code {"products": [...]}}, one-time products and subscriptions. */
    public static void products(Activity activity, long token, JSONObject arguments) throws JSONException {
        JSONArray ids = arguments.getJSONArray("ids");
        connected(activity, token, () -> {
            JSONArray found = new JSONArray();
            String[] types = {BillingClient.ProductType.INAPP, BillingClient.ProductType.SUBS};
            int[] remaining = {types.length};
            for (String type : types) {
                List<QueryProductDetailsParams.Product> list = new ArrayList<>();
                for (int i = 0; i < ids.length(); i++) {
                    list.add(QueryProductDetailsParams.Product.newBuilder().setProductId(ids.optString(i)).setProductType(type).build());
                }
                if (list.isEmpty()) {
                    finishProducts(token, found, remaining);
                    continue;
                }
                QueryProductDetailsParams params = QueryProductDetailsParams.newBuilder().setProductList(list).build();
                client.queryProductDetailsAsync(params, (result, products) -> {
                    synchronized (found) {
                        if (result.getResponseCode() == BillingClient.BillingResponseCode.OK && products != null) {
                            for (ProductDetails product : products.getProductDetailsList()) {
                                details.put(product.getProductId(), product);
                                try {
                                    found.put(encode(product));
                                } catch (JSONException e) {
                                    // A product JSON can't hold is left out.
                                }
                            }
                        }
                    }
                    finishProducts(token, found, remaining);
                });
            }
        });
    }

    private static void finishProducts(long token, JSONArray found, int[] remaining) {
        synchronized (found) {
            if (--remaining[0] > 0) return;
            JSONObject answer = new JSONObject();
            try {
                answer.put("products", found);
            } catch (JSONException e) {
                PlayLibraries.fail(token, 6, e.toString());
                return;
            }
            PlayLibraries.succeed(token, answer);
        }
    }

    /**
     * {@code {"id", "offerToken"?, "accountId"?}}: shows Play's purchase sheet for a product {@link #products} fetched.
     * Answers {@code {"purchases": [...]}}, or cancelled, or the response code.
     */
    public static void purchase(Activity activity, long token, JSONObject arguments) throws JSONException {
        String id = arguments.getString("id");
        connected(activity, token, () -> {
            ProductDetails product = details.get(id);
            if (product == null) {
                PlayLibraries.fail(token, BillingClient.BillingResponseCode.ITEM_UNAVAILABLE, "no details for " + id);
                return;
            }
            BillingFlowParams.ProductDetailsParams.Builder item = BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(product);
            String offer = arguments.optString("offerToken", "");
            if (!offer.isEmpty()) item.setOfferToken(offer);
            List<BillingFlowParams.ProductDetailsParams> items = new ArrayList<>();
            items.add(item.build());
            BillingFlowParams.Builder flow = BillingFlowParams.newBuilder().setProductDetailsParamsList(items);
            String account = arguments.optString("accountId", "");
            if (!account.isEmpty()) flow.setObfuscatedAccountId(account);
            synchronized (Billing.class) {
                if (purchasing != 0) {
                    PlayLibraries.fail(token, BillingClient.BillingResponseCode.DEVELOPER_ERROR, "a purchase is in progress");
                    return;
                }
                purchasing = token;
            }
            BillingResult result = client.launchBillingFlow(activity, flow.build());
            if (result.getResponseCode() != BillingClient.BillingResponseCode.OK) {
                synchronized (Billing.class) {
                    purchasing = 0;
                }
                PlayLibraries.fail(token, result.getResponseCode(), result.getDebugMessage());
            }
        });
    }

    /** The user's purchases, one-time and subscriptions: {@code {"purchases": [...]}}. */
    public static void purchases(Activity activity, long token, JSONObject arguments) {
        connected(activity, token, () -> {
            JSONArray all = new JSONArray();
            String[] types = {BillingClient.ProductType.INAPP, BillingClient.ProductType.SUBS};
            int[] remaining = {types.length};
            int[] failure = {BillingClient.BillingResponseCode.OK};
            for (String type : types) {
                QueryPurchasesParams params = QueryPurchasesParams.newBuilder().setProductType(type).build();
                client.queryPurchasesAsync(params, (result, purchases) -> {
                    synchronized (all) {
                        if (result.getResponseCode() == BillingClient.BillingResponseCode.OK) {
                            for (Purchase purchase : purchases) {
                                try {
                                    all.put(encode(purchase, type));
                                } catch (JSONException e) {
                                    // Left out.
                                }
                            }
                        } else {
                            failure[0] = result.getResponseCode();
                        }
                        if (--remaining[0] > 0) return;
                        if (failure[0] != BillingClient.BillingResponseCode.OK && all.length() == 0) {
                            PlayLibraries.fail(token, failure[0], result.getDebugMessage());
                            return;
                        }
                        JSONObject answer = new JSONObject();
                        try {
                            answer.put("purchases", all);
                        } catch (JSONException e) {
                            PlayLibraries.fail(token, 6, e.toString());
                            return;
                        }
                        PlayLibraries.succeed(token, answer);
                    }
                });
            }
        });
    }

    /** {@code {"purchaseToken"}}: acknowledges a purchase, as Play needs within three days. */
    public static void acknowledge(Activity activity, long token, JSONObject arguments) throws JSONException {
        String purchaseToken = arguments.getString("purchaseToken");
        connected(activity, token, () -> client.acknowledgePurchase(
            AcknowledgePurchaseParams.newBuilder().setPurchaseToken(purchaseToken).build(), result -> answer(token, result)));
    }

    /** {@code {"purchaseToken"}}: consumes a purchase, so the product can be bought again. */
    public static void consume(Activity activity, long token, JSONObject arguments) throws JSONException {
        String purchaseToken = arguments.getString("purchaseToken");
        connected(activity, token, () -> client.consumeAsync(
            ConsumeParams.newBuilder().setPurchaseToken(purchaseToken).build(), (result, consumed) -> answer(token, result)));
    }

    /** The country Play bills the user in: {@code {"countryCode": ISO 3166-1 alpha-2}}. */
    public static void country(Activity activity, long token, JSONObject arguments) {
        connected(activity, token, () -> client.getBillingConfigAsync(GetBillingConfigParams.newBuilder().build(), (result, config) -> {
            if (result.getResponseCode() != BillingClient.BillingResponseCode.OK || config == null) {
                PlayLibraries.fail(token, result.getResponseCode(), result.getDebugMessage());
                return;
            }
            JSONObject answer = new JSONObject();
            try {
                answer.put("countryCode", config.getCountryCode());
            } catch (JSONException e) {
                PlayLibraries.fail(token, 6, e.toString());
                return;
            }
            PlayLibraries.succeed(token, answer);
        }));
    }

    private static void answer(long token, BillingResult result) {
        if (result.getResponseCode() == BillingClient.BillingResponseCode.OK) {
            PlayLibraries.succeed(token, new JSONObject());
        } else {
            PlayLibraries.fail(token, result.getResponseCode(), result.getDebugMessage());
        }
    }

    /** Runs {@code body} on a connected client; fails the call if Play can't be reached. */
    private static void connected(Activity activity, long token, Runnable body) {
        synchronized (Billing.class) {
            if (client == null) {
                client = BillingClient.newBuilder(activity.getApplicationContext())
                    .setListener(Billing::purchasesUpdated)
                    .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
                    .build();
            }
            if (client.isReady()) {
                body.run();
                return;
            }
            waiting.put(token, body);
            if (connecting) return;
            connecting = true;
        }
        client.startConnection(new BillingClientStateListener() {
            @Override
            public void onBillingSetupFinished(BillingResult result) {
                Map<Long, Runnable> ready;
                synchronized (Billing.class) {
                    connecting = false;
                    ready = new LinkedHashMap<>(waiting);
                    waiting.clear();
                }
                boolean connected = result.getResponseCode() == BillingClient.BillingResponseCode.OK;
                for (Map.Entry<Long, Runnable> call : ready.entrySet()) {
                    if (connected) {
                        call.getValue().run();
                    } else {
                        PlayLibraries.fail(call.getKey(), result.getResponseCode(), result.getDebugMessage());
                    }
                }
            }

            @Override
            public void onBillingServiceDisconnected() {
                synchronized (Billing.class) {
                    connecting = false;
                }
            }
        });
    }

    private static void purchasesUpdated(BillingResult result, List<Purchase> purchases) {
        long token;
        synchronized (Billing.class) {
            token = purchasing;
            purchasing = 0;
        }
        JSONObject answer = new JSONObject();
        try {
            JSONArray list = new JSONArray();
            if (purchases != null) for (Purchase purchase : purchases) list.put(encode(purchase, null));
            answer.put("purchases", list);
        } catch (JSONException e) {
            if (token != 0) PlayLibraries.fail(token, 6, e.toString());
            return;
        }
        int code = result.getResponseCode();
        if (token == 0) {
            if (code != BillingClient.BillingResponseCode.OK) return;
            try {
                answer.put("type", "purchases");
            } catch (JSONException e) {
                return;
            }
            PlayLibraries.event("Billing", answer);
        } else if (code == BillingClient.BillingResponseCode.OK) {
            PlayLibraries.succeed(token, answer);
        } else if (code == BillingClient.BillingResponseCode.USER_CANCELED) {
            PlayLibraries.deliver(token, PlayLibraries.CANCELLED, "{}");
        } else {
            PlayLibraries.fail(token, code, result.getDebugMessage());
        }
    }

    private static JSONObject encode(ProductDetails product) throws JSONException {
        JSONObject object = new JSONObject();
        object.put("id", product.getProductId());
        object.put("type", product.getProductType());
        object.put("name", product.getName());
        object.put("description", product.getDescription());
        ProductDetails.OneTimePurchaseOfferDetails once = product.getOneTimePurchaseOfferDetails();
        if (once != null) object.put("price", price(once.getPriceAmountMicros(), once.getPriceCurrencyCode(), once.getFormattedPrice()));
        List<ProductDetails.SubscriptionOfferDetails> offers = product.getSubscriptionOfferDetails();
        if (offers != null) {
            JSONArray list = new JSONArray();
            for (ProductDetails.SubscriptionOfferDetails offer : offers) {
                JSONObject entry = new JSONObject();
                entry.put("basePlanId", offer.getBasePlanId());
                if (offer.getOfferId() != null) entry.put("offerId", offer.getOfferId());
                entry.put("offerToken", offer.getOfferToken());
                JSONArray phases = new JSONArray();
                for (ProductDetails.PricingPhase phase : offer.getPricingPhases().getPricingPhaseList()) {
                    JSONObject encoded = price(phase.getPriceAmountMicros(), phase.getPriceCurrencyCode(), phase.getFormattedPrice());
                    encoded.put("period", phase.getBillingPeriod());
                    encoded.put("cycles", phase.getBillingCycleCount());
                    encoded.put("recurrence", phase.getRecurrenceMode());
                    phases.put(encoded);
                }
                entry.put("phases", phases);
                list.put(entry);
            }
            object.put("offers", list);
        }
        return object;
    }

    private static JSONObject price(long micros, String currency, String formatted) throws JSONException {
        JSONObject object = new JSONObject();
        object.put("micros", micros);
        object.put("currency", currency);
        object.put("formatted", formatted);
        return object;
    }

    private static JSONObject encode(Purchase purchase, String type) throws JSONException {
        JSONObject object = new JSONObject();
        if (purchase.getOrderId() != null) object.put("orderId", purchase.getOrderId());
        JSONArray ids = new JSONArray();
        int quantity = 1;
        boolean autoRenewing = false;
        for (Purchase.Product product : purchase.getProductsList()) {
            ids.put(product.getProductId());
            quantity = Math.max(quantity, product.getQuantity());
            autoRenewing |= Boolean.TRUE.equals(product.isAutoRenewing());
        }
        object.put("products", ids);
        object.put("purchaseToken", purchase.getPurchaseToken());
        object.put("purchaseTime", purchase.getPurchaseTime());
        object.put("state", purchase.getPurchaseState());
        object.put("acknowledged", purchase.isAcknowledged());
        object.put("autoRenewing", autoRenewing);
        object.put("quantity", quantity);
        if (type != null) object.put("type", type);
        if (purchase.getAccountIdentifiers() != null && purchase.getAccountIdentifiers().getObfuscatedAccountId() != null) {
            object.put("accountId", purchase.getAccountIdentifiers().getObfuscatedAccountId());
        }
        object.put("originalJson", purchase.getOriginalJson());
        object.put("signature", purchase.getSignature());
        return object;
    }
}
