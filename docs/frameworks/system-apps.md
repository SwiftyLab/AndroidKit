[AndroidKit](../../README.md) / [Other frameworks](README.md)

# System apps' frameworks

PassKit, MessageUI, StoreKit, Contacts and ContactsUI, and EventKit and EventKitUI, over Android's other apps.

On this page:

- [PassKit](#passkit)
- [MessageUI](#messageui)
- [StoreKit](#storekit)
- [Contacts and ContactsUI](#contacts-and-contactsui)
- [EventKit and EventKitUI](#eventkit-and-eventkitui)

PassKit, MessageUI, StoreKit, Contacts, ContactsUI, EventKit and EventKitUI hand off to Android's other apps and
providers: the mail and SMS apps, the contacts app's picker, the calendar app's editor and the calendar provider. They
reach them through UIKitPlatform's `SystemAppServices` ([SystemApps.swift](../../Sources/UIKitPlatform/SystemApps.swift)),
which NDKPlatform provides through AndroidJNIServices' [SystemApps.swift](../../Sources/AndroidJNIServices/SystemApps.swift)
and [SystemAppsBridge.java](../../Android/java/com/soumyamahunt/androidkit/SystemAppsBridge.java). The bridge starts other
apps' activities for their result from a headless fragment of its own, so the activity needs no changes, and reports
back through `DocumentsBridge`'s native callback, so it needs the document helpers too. Without the Java classes
(`hasCode="false"`) or without the services, the frameworks act as on an iOS device without the feature: nothing can
send mail or texts, and the stores aren't authorized. Tests set `SystemAppServicesOverride.services` to a fake.

<details>
<summary>More about System apps' frameworks</summary>

Payments, identity documents, in-app purchases and in-app reviews on Android come from Google libraries (Google Pay,
Credential Manager, Play Billing, Play In-App Review) that AndroidKit doesn't depend on itself. PassKit and StoreKit
go through providers, `PaymentProviders.current`, `IdentityDocumentProviders.current`, `StoreProviders.current` and
`ReviewProviders.current`, whose defaults call those libraries through AndroidKit's bridges to them
([Play libraries](../uikit/packaging.md#play-libraries)). An app that wants one adds the library to its
`DEPENDENCIES` file and packages with `make apk PACKAGING=gradle DEPENDENCIES=...`; without it, the default behaves as
an iPhone without Apple Pay, an ID in Wallet or the App Store. An app can also set a provider of its own, for
another payment SDK or store.

The controllers (`MFMailComposeViewController`, `MFMessageComposeViewController`, `CNContactPickerViewController`,
`EKEventEditViewController`, `PKPaymentAuthorizationViewController`) are presented as on iOS. While the other app is up,
each stands over the presenter, transparent with a light dim, and starts the other app as it appears. When the user comes back it
tells its delegate. As on iOS, the composers', the event editor's and the payment controller's delegates dismiss them, and the
contact picker dismisses itself. A controller whose delegate is missing, or lacks the optional method, dismisses itself.

The controllers are `@MainActor`, as on iOS. Their delegate protocols (`MFMailComposeViewControllerDelegate`,
`MFMessageComposeViewControllerDelegate`, `CNContactPickerDelegate`, `EKEventEditViewDelegate`,
`PKPaymentAuthorizationViewControllerDelegate`) aren't isolated, also as on iOS, so a class that conforms to one isn't
made `@MainActor` by that and can be created off the main actor. The controllers call their delegates only on the main
thread; a `@MainActor` delegate conforms with `@preconcurrency`, as it would on iOS.

The app's manifest needs what it uses:

- `<queries>` for `canSendMail()` and `canSendText()`: an `<intent>` with the action `android.intent.action.SENDTO` and
  `<data android:scheme="mailto" />`, and another with `smsto`.
- `READ_CONTACTS` for a picked contact's details, and `READ_CALENDAR` and `WRITE_CALENDAR` for `EKEventStore`.
- The `UIKitFileProvider` provider (see [Documents, printing and notifications](../uikit/services.md#documents-printing-and-notifications))
  for mail attachments.

</details>

## PassKit

Payment requests and the payment sheets over a swappable payment provider, and Wallet passes read from `.pkpass`
files.

<details>
<summary>More about PassKit</summary>

Payments: `PKPaymentRequest` (merchant, country, currency, networks, capabilities, merchant category code, summary
items, shipping methods and contacts, coupon codes, deferred, recurring and automatic reload payments, multi-merchant
token contexts), the summary item kinds (`PKShippingMethod` with its `PKDateComponentsRange`,
`PKDeferredPaymentSummaryItem`, `PKRecurringPaymentSummaryItem`, `PKAutomaticReloadPaymentSummaryItem`, the
disbursement items), `PKContact`, `PKDisbursementRequest`, `PKPaymentNetwork`, `PKMerchantCapability`, `PKPayment` with
its `PKPaymentToken`, `PKPaymentMethod` and contacts, `PKPaymentAuthorizationResult` with `PKPaymentOrderDetails`, the
update classes the delegates answer with (`PKPaymentRequestShippingMethodUpdate`, `...ShippingContactUpdate`,
`...PaymentMethodUpdate`, `...CouponCodeUpdate`, `...MerchantSessionUpdate`), the error types (`PKPaymentError`,
`PKPassKitError`, `PKDisbursementError`, their domains and keys, and `PKPaymentRequest`'s and `PKDisbursementRequest`'s
error factories; an `NSError` in their domain casts back with `as?` and matches `catch PKPaymentError.X`), both payment
sheets (`PKPaymentAuthorizationViewController` and the view-less `PKPaymentAuthorizationController`) with their delegates,
and `PKPaymentButton`.

Payments go through `PaymentProviders.current`, a `PaymentProvider`
([PaymentProvider.swift](../../Sources/PassKit/PaymentProvider.swift)). It answers `canMakePayments` and
`supportsDisbursements`, shows its own payment sheet for a request, and tells the `PaymentSession` it's given what the
user does there: `authorize`, `selectShippingMethod`, `selectShippingContact`, `selectPaymentMethod`, `changeCouponCode`
and, once the sheet has closed, `finish`. The session passes each event to the controller's delegate and the answer
back; the controller first takes the answer's summary items and shipping methods into the request, so the provider can
read the sheet's state from `session.request`. A delegate implements each event in any of its forms: the handler form,
the async form or the older completion form. The controller calls the handler form; its default calls the older form,
whose default has the async form answer, so whichever one the delegate has answers. With none, a payment fails and a
change keeps the request as it is. `PKPaymentAuthorizationController.present` reports false when the provider can't
pay; `dismiss` asks the provider to close its sheet (`dismissPaymentSheet(for:)`), and the controller stays alive while
its sheet is up, as on iOS. A disbursement goes to the provider as the same details in a `PKPaymentRequest`, with
`session.disbursementRequest` set.

The default, `GooglePayPaymentProvider` ([GooglePay.swift](../../Sources/PassKit/GooglePay.swift)), shows Google
Pay's sheet when the app depends on `com.google.android.gms:play-services-wallet`. The request becomes Google Pay's
`PaymentDataRequest` JSON: the summary items' total, the currency and country, the networks and capabilities as
allowed card networks and authentication methods, and the contact fields and shipping countries asked for. The
sheet's answer is the payment: its token (the gateway's or the direct one) in `PKPaymentToken.paymentData`, the card's
network and funding source in `PKPaymentMethod`, and the billing and shipping contacts. The tokenization is configured
in the Info.plist's `GooglePay` dictionary (`Environment` `TEST` or `PRODUCTION`, `MerchantName`, `MerchantID`,
`Gateway`, `GatewayMerchantID`, or `DirectPublicKey`). `canMakePayments()` is true when Google Pay is there, and
`canMakePayments(usingNetworks:)` is Google Pay's `isReadyToPay` answer for a card on those networks. Without the
library it can't pay: `canMakePayments()` is false and `PKPaymentAuthorizationViewController(paymentRequest:)`
returns nil, as on an iPhone without Apple Pay. `UnavailablePaymentProvider` is that, for an app that wants no
payments.

Wallet passes: `PKPass(data:)` reads a `.pkpass` file itself, in Swift: the zip archive (stored or deflated, through
zlib), the pass JSON, the `.lproj` strings for the user's languages, the icon, and the manifest, whose SHA-1 hashes it
checks against every file. Its properties (`passTypeIdentifier`, `serialNumber`, `organizationName`,
`localizedDescription`, `localizedName`, `relevantDates`, `webServiceURL`, `authenticationToken`, `userInfo`, `icon`)
and `localizedValue(forFieldKey:)` come from them. `PKPassLibrary.addPasses` (with passes, their data or a `.pkpasses`
archive) and `PKAddPassesViewController` hand the files to the wallet app, the one that opens
`application/vnd.apple.pkpass` (Google Wallet does), through `ACTION_VIEW` and `UIKitFileProvider`. The controller
stands over the presenter like the other controllers that open another app, and tells its delegate
`addPassesViewControllerDidFinish` when the user is back. `PKAddPassButton` is the button to start that.

</details>

<details>
<summary>Limits (11 items)</summary>

- **Google Pay, not Apple Pay.** Payments go through Google Pay when the app depends on
  `com.google.android.gms:play-services-wallet` (see [Play libraries](../uikit/packaging.md#play-libraries)), with
  its gateway or direct tokenization; the token is Google Pay's, which the payment processor must accept. Google Pay
  collects the contact fields it has (no phonetic names), doesn't let the app update the sheet while it's up (the
  delegate's shipping, payment method and coupon changes aren't called), and has no disbursements or merchant
  sessions. `canMakePayments(usingNetworks:)` is false until Google Pay's first answer for those networks arrives.
  Without the library no payment can be made, and `supportsDisbursements` is false unless another provider says
  otherwise.
- **Android additions.** `PKPayment(token:)`, `PKPayment(token:billingContact:shippingContact:shippingMethod:)`,
  `PKPaymentToken(paymentData:transactionIdentifier:paymentMethod:)` and `PKPaymentMethod(displayName:network:type:)`
  exist so providers can hand payments back. `PKPaymentMethod.secureElementPass` is always nil.
- **The buttons have no artwork.** `PKPaymentButton` is a rounded button with the provider's
  `paymentButtonTitle(for:)` (by default "Pay", "Book", "Buy" and so on for its type), in black, white or outlined white;
  `.automatic` is black in light mode and white in dark mode. `disableCardArt` changes nothing. `PKAddPassButton` says
  "Add to Wallet" in black, outlined or not. A provider that needs its brand's button should put its own view in its
  place.
- **The initializer checks less.** It returns nil when the provider can't pay or the request has no summary items,
  currency or country. iOS also rejects some malformed requests that this doesn't.
- **Network names.** The newer `PKPaymentNetwork` constants' raw values are this module's own; providers map them by
  constant, not by string.
- **Passes aren't verified against Apple.** `PKPass(data:)` needs a `signature` file and a manifest that matches, but can't
  check the PKCS #7 signature against Apple's certificates. `passURL` is nil, `isRemotePass` false, `passType`
  `.barcode`, and `deviceName` the device's name.
- **Adding is handing over.** The wallet app shows each pass for the user to add; `addPasses` answers `.shouldReviewPasses`
  when an app opened them and `.didCancelAddPasses` when none could, as it can't know what the user did there.
  `isPassLibraryAvailable()` and `canAddPasses()` are true wherever the platform can open files in other apps. Several
  passes open one after the other, the first on top. Background adding is always `.restricted`, and automatic pass
  presentation suppression answers `.notSupported`.
- **The merchant session.** Android's providers never ask for one, so the merchant session delegate methods are never
  called.
- **Payment setup is the system's page.** `PKPassLibrary.openPaymentSetup()` opens Android's contactless payment
  settings (`android.settings.NFC_PAYMENT_SETTINGS`), where the user picks the wallet app, and does nothing on a
  device without that page; `openPaymentSetup(merchantIdentifier:)` opens the same page.
- **Verify with Wallet needs a provider.** `PKIdentityAuthorizationController`, `PKIdentityRequest`, the
  descriptors (`PKIdentityDriversLicenseDescriptor`, `PKIdentityPhotoIDDescriptor`, `PKIdentityNationalIDCardDescriptor`,
  `PKIdentityAnyOfDescriptor`), the elements (ISO 18013-5 names), intents to store, `PKIdentityDocument`,
  `PKIdentityError` and `PKIdentityButton` are all there; the documents come from `IdentityDocumentProviders.current`,
  AndroidKit's own `IdentityDocumentProvider` protocol. The default, `CredentialManagerIdentityProvider`, asks
  Android's Credential Manager when the app depends on `androidx.credentials:credentials` (and
  `credentials-play-services-auth`): the request becomes an unsigned OpenID4VP request for ISO mdoc documents (an
  mDL, an ISO 23220 photo ID or an EU personal ID), and the system's picker lets the user share one from a wallet
  app. `PKIdentityDocument.encryptedData` is then the wallet's response JSON, not Apple's encrypted document: the
  server verifies the mdoc device response in its `vp_token` against the nonce, and `merchantIdentifier` isn't
  sent. `canRequestDocument` can't tell whether the user has such a document, so it's true whenever Credential
  Manager is there. Without it no document can be requested and `requestDocument` throws
  `PKIdentityError.notSupported`. A request with no elements throws `noElementsRequested`,
  and a second one while the first runs `requestAlreadyInProgress`. `PKIdentityButton` draws its label as text, not
  Apple's artwork.
- **Unavailable on Android** (a use is a compile error saying why): reading, replacing and removing the wallet's passes
  (`PKPassLibrary.passes()`, `passes(of:)`, `containsPass`, `pass(withPassTypeIdentifier:serialNumber:)`, `replacePass`,
  `removePass`), as Android's wallets don't let other apps at them; the secure element's cards (`passes(withReaderIdentifier:)`,
  `remoteSecureElementPasses`, `present`, `activate`, `serviceProviderData`, `encryptedServiceProviderData`, `sign`,
  `canAddSecureElementPass`, `isSecureElementPassActivationAvailable` and their older forms, and the transit and
  stored-value pass properties); in-app provisioning into Apple Wallet (`PKAddPaymentPassViewController`,
  `PKAddSecureElementPassViewController`, the shareable pass and identity document configurations, and
  `PKAddPassesViewController(issuerData:signature:)`), as Android issuers use their wallet's own push provisioning SDK;
  car keys (`PKVehicleConnectionSession`, `PKAddCarKeyPassConfiguration`), the Japanese Individual Number Card
  (`JPKIPassContents`), the issuer provisioning and barcode payment extension points, Apple Pay Later's view and
  checks (`PKPayLaterView`, `PKPayLater`), and the `ABRecord` addresses of the AddressBook era.

</details>

## MessageUI

The mail and message composers, which hand the message to Android's mail and messaging apps.

<details>
<summary>More about MessageUI</summary>

`MFMailComposeViewController` (`canSendMail()`, recipients, subject, plain or HTML body, attachments) and
`MFMessageComposeViewController` (`canSendText()`, recipients, body), with their delegates and results. `MFMailDraft`
and `MFMailComposeControllerDeferredAction` are there as values, and the text availability notification
(`MFMessageComposeViewControllerTextMessageAvailabilityDidChange`, with
`MFMessageComposeViewControllerTextMessageAvailabilityKey`) and its typed form
(`MFMessageComposeViewController.TextMessageAvailabilityDidChangeMessage`, `.textMessageAvailabilityDidChange`)
convert both ways. The mail
composer opens the mail app's compose screen with `ACTION_SENDTO` on `mailto:`. With attachments it uses `ACTION_SEND`
(`ACTION_SEND_MULTIPLE` for several), sent only to the mail apps (those that handle `mailto:`), each by package, with a
chooser when there are several. A `mailto:` selector can't do that: since Android 14 the activity it finds must also
take the `ACTION_SEND` intent, and a mail app's often doesn't. The attachments are written to the
temporary directory and handed out through `UIKitFileProvider`. The message composer uses `ACTION_SENDTO` on
`smsto:` with the numbers separated by `;` and the body as `sms_body`.

</details>

<details>
<summary>Limits (6 items)</summary>

- **The result is always `.sent`.** Mail and SMS apps don't tell the app what the user did, so when the user comes back
  the delegate hears `.sent`, even after a cancel or a saved draft. It hears `.failed` (with
  `MFMailComposeError.Code.sendFailed` for mail) when no app could open the compose screen.
- **Unavailable on Android** (a compile error there): `setPreferredSendingEmailAddress(_:)` (mail intents can't name
  the account; the mail app chooses it), `disableUserAttachments()` (SMS apps don't hide their attachment button),
  `insertCollaborationItemProvider` on both composers (there are no shared collaborations), the message composer's
  `message` (there are no iMessage apps), and the compose assistant (`MFComposeAssistantViewController`, its
  delegate, and `WritingAssistant`: there's no system writing assistant).
- **Text availability never changes.** Nothing posts `MFMessageComposeViewControllerTextMessageAvailabilityDidChange`;
  ask `canSendText()` again when the app comes back to the front.
- **HTML bodies** go as `EXTRA_HTML_TEXT` and as text. Most mail apps show the markup as plain text.
- **Attachment files stay in the cache folder,** as the mail app may read them after the user is back; Android clears
  it when it needs the space.
- **No subjects or attachments in texts.** `canSendSubject()` and `canSendAttachments()` are false, the
  `addAttachment` methods return false, `attachments` is nil, and `subject` is kept and not sent, as on an iPhone
  that can't send them.

</details>

## StoreKit

StoreKit 2's products, purchases, transactions and subscriptions, StoreKit 1's products request and payment queue, and
review requests. The store behind the API is a `StoreProvider`
([StoreProvider.swift](../../Sources/StoreKit/StoreProvider.swift)); the default sells through Google Play Billing:

<details>
<summary>More about StoreKit</summary>

- **`StoreProviders.current`** answers `Product.products(for:)`, `purchase(options:)` (and `purchase(confirmIn:)`),
  `Transaction.all`, `unfinished`, `latest(for:)`, `finish()`, `AppStore.sync()`, `canMakePayments`,
  `Storefront.current`, `AppTransaction.shared` and the subscription statuses. A provider writes four requirements
  (whether payments can be made, the products, a purchase, the transaction history); the rest default to what can be
  worked out from the history. StoreKit itself works out `Transaction.currentEntitlements` (the latest unexpired,
  unrevoked, not upgraded transaction of each non-consumable and subscription), `Product.SubscriptionInfo.status(for:)`
  and `isEligibleForIntroOffer(for:)`. A provider reports renewals, refunds and approved purchases with
  `StoreProviders.post(_:)` to `Transaction.updates`, and changes to `Product.SubscriptionInfo.Status.updates`,
  `Storefront.updates` and `Message.messages`.
- **`PlayBillingStoreProvider`** ([PlayBilling.swift](../../Sources/StoreKit/PlayBilling.swift)), the default, sells
  through Google Play Billing when the app depends on `com.android.billingclient:billing` (see
  [Play libraries](../uikit/packaging.md#play-libraries)). Products are the Play Console's one-time products
  (non-consumable, or consumable when the Info.plist's `PlayBillingConsumables` array lists them) and subscriptions
  (auto-renewable, with their base plan's price and period, and developer offers as the introductory and promotional
  offers). A purchase is Play's purchase sheet, with the base plan or the offer named by `promotionalOfferID`, and
  `appAccountToken` as the obfuscated account ID; it ends `.pending` while Play waits for the payment. Transactions
  are the purchases Play has for the user, and `finish()` consumes a consumable and acknowledges anything else.
  Purchases made outside the app, and pending ones that complete, reach `Transaction.updates`. `Storefront.current`
  is Play's billing country. `canMakePayments` is false once Play says billing is unavailable (no Play Store, or an
  account that can't pay), until a call works again. Without the library it has no products and can't take
  payments.
- **`UnavailableStoreProvider`** has no products and can't take payments: `canMakePayments` is false,
  `products(for:)` returns none, and `purchase` and `AppStore.sync()` throw `StoreKitError.unsupported`.
- **`LocalStoreProvider`** ([LocalStoreProvider.swift](../../Sources/StoreKit/LocalStoreProvider.swift)) is a store in the
  app, as Xcode's StoreKit testing is: it sells products made in code or read from a StoreKit configuration file (the
  `.storekit` JSON, with its consumables, non-consumables, non-renewing subscriptions and subscription groups with their
  introductory, promotional and win-back offers), asks the user to confirm in an alert, charges nothing, and signs its
  transactions, renewal info and app transaction with a P-256 key of its own (`verificationKey`). It can keep its
  transactions in a file, and has controls for what a store does by itself: `asksToBuy` with
  `approvePendingPurchases()`, `refund(transactionID:)`, `renewSubscriptions(asOf:)`, `expireSubscription(productID:)`,
  `setAutoRenew(_:productID:)`, `nextPurchaseError`. It's for tests, demos and development, never a release build.

Values are as on iOS: `Product`, `Transaction`, `Product.SubscriptionInfo` with its offers, pricing terms and renewal
info, `Product.SubscriptionPeriod` (`dateRange(referenceDate:)`, the presets, ISO 8601 periods), `Storefront` (ISO
3166-1 alpha-3 country codes, the country's currency), `AppStore.Environment`, the errors. `VerificationResult` carries
the signature as a JSON Web Signature (`JSONWebSignature`, ES256): `jwsRepresentation`, `headerData`, `payloadData`,
`signature` and `signedData` read it, and the payload is the value's `jsonRepresentation`, with the App Store Server
API's field names. Store providers make the values with initializers iOS doesn't have and attach a signature with
`signed(_:)`. StoreKit 1's `SKProductsRequest`, `SKProduct` (with its discounts and periods), `SKPayment` and
`SKMutablePayment`, `SKPaymentQueue` (adding payments, finishing, restoring, observers, the storefront) and `SKError` go
through the same provider: a payment is a `purchase` call, a restore is `AppStore.sync()` and the provider's
transactions, and the observers hear `Transaction.updates` while there are any.

`AppStore.showManageSubscriptions(in:)` opens Google Play's subscriptions page for the app, and the deprecated
`presentOfferCodeRedeemSheet(in:)` and `SKPaymentQueue.presentCodeRedemptionSheet()` its redeem page, unless the
provider has its own. `AppStore.deviceVerificationID` is a UUID kept in `UserDefaults`.

Reviews: `AppStore.requestReview(in:)` and `SKStoreReviewController.requestReview(in:)` (and the deprecated
`requestReview()`) go through `ReviewProviders.current`, a `ReviewProvider`
([Review.swift](../../Sources/StoreKit/Review.swift)). iOS decides whether to show its prompt; on Android the Play In-App
Review API decides. Three come with StoreKit:

- `PlayReviewProvider`, the default, runs Play's In-App Review flow when the app depends on
  `com.google.android.play:review`, and otherwise does what `NoReviewProvider` does.
- `NoReviewProvider` shows nothing and logs the request, as iOS does when it decides not to prompt.
- `StoreListingReviewProvider(packageName:)` opens the app's Play Store page (`market://details?id=`, or the web page
  without a store app), at most once every 120 days by default. It remembers when in `UserDefaults`.

</details>

<details>
<summary>Limits (8 items)</summary>

- **Google Play Billing's purchases.** Selling needs the app to depend on `com.android.billingclient:billing` (see
  [Play libraries](../uikit/packaging.md#play-libraries)). Play signs a purchase with the app's RSA licensing key,
  not the App Store's ES256 chain: a transaction is `.verified` when the Info.plist's `PlayBillingPublicKey` (the
  base64 key from the Play Console) checks Play's signature, `.unverified` with `invalidSignature` when it doesn't,
  and with `invalidCertificateChain` without the key. `jwsRepresentation` is empty, as Play's signature isn't a JWS;
  servers check the purchase token with Play's Developer API. Play gives no expiration dates (the purchases it lists
  are the active ones), revocations, quantities above one for subscriptions, or non-renewing subscriptions; the
  transaction ID is a hash of Play's purchase token, the same on every launch, and `originalID` is the same ID.
  Subscription groups are one subscription each, named after it, and product types can't be told apart from a
  purchase alone for products that weren't fetched: a one-time product is non-consumable unless
  `PlayBillingConsumables` lists it.
- **The review prompt is Play's.** Without `com.google.android.play:review` in the app, nothing shows; with it, Play
  decides when its rating card appears, as iOS does, and says nothing about whether it did.
- **Signatures aren't Apple's.** `LocalStoreProvider` signs with its own key, which `verificationKey` checks; servers
  that check App Store signatures reject them. Without a provider that signs, the default subscription statuses carry
  renewal info as verified as its transaction, with an empty signature, and `AppTransaction.shared` is made from the
  bundle (the first time StoreKit was asked stands for the purchase date) and is `.unverified`.
- **Refunds.** Google Play takes refund requests on its website: `Transaction.beginRefundRequest` throws
  `RefundRequestError.failed` unless the provider does better (`LocalStoreProvider` refunds at once).
  `presentOfferCodeRedeemSheet(from:options:)` throws `StoreKitError.unsupported` unless the provider has a sheet.
- **Storefront IDs.** `Storefront.id` is the alpha-3 country code unless the provider gives the store's own.
- **Names in English.** The `localizedDescription` of the kinds, states and reasons, and
  `Product.SubscriptionPeriod.Unit.FormatStyle`, are English. `Product.subscriptionPeriodFormatStyle` isn't here:
  Android's Foundation has no working `Date.ComponentsFormatStyle`.
- **StoreKit 1's delegates.** `SKProductsRequest.delegate` is typed `SKRequestDelegate`, as Swift can't narrow an
  inherited property; it's called as an `SKProductsRequestDelegate` when it is one. `SKPaymentTransactionObserver`'s
  `paymentQueue(_:shouldAddStorePayment:for:)` and `SKPaymentQueueDelegate`'s methods are never called.
- **Isolation.** `AppStore.requestReview(in:)` is strictly `@MainActor`, as on iOS; `SKStoreReviewController` and
  the `ReviewProvider` types are `@preconcurrency @MainActor`. `StoreProvider` is `Sendable`, with its UI methods on
  the main actor.

</details>

<details>
<summary>Unavailable on Android</summary>

**Unavailable on Android** (a compile error naming the reason): what only the App Store has. Advanced Commerce
(`AdvancedCommerceProduct`, the `advancedCommerceInfo` of transactions and renewal info), merchandising sheets
(`AppStore.presentMerchandising`), Apple-managed multi-seat consent and invitations, external purchase entitlements
(`ExternalPurchase`, `ExternalPurchaseLink`, `ExternalPurchaseCustomLink`, `ExternalLinkAccount`),
`PaymentMethodBinding`, promoted purchases (`PurchaseIntent`, `Product.PromotionInfo`,
`SKProductStorePromotionController`), hosted content (`SKDownload` and the queue's download methods,
`StoreDownloaderExtension`), ad attribution (`SKAdNetwork`, `SKAdImpression`, `SKANError`), Apple Arcade
(`SKArcadeService`), Apple Music (`SKCloudServiceController`, `SKCloudServiceSetupViewController` and their keys),
`SKOverlay`, `SKStoreProductViewController` and its `SKStoreProductParameter` keys (they take App Store IDs), receipts
(`SKReceiptRefreshRequest`, the `SKReceiptProperty` keys, `SKTerminateForInvalidReceipt()`), and
`SKPaymentQueue.showPriceConsentIfNeeded()`, as Google Play asks for price increase consent in its own screens. The
generated ones are listed in [StoreKit.tsv](../../Tools/UIKitStubGen/Unavailable/StoreKit.tsv).

</details>

## Contacts and ContactsUI

Contacts reads and writes the device's contacts through `ContactsContract`. `CNContactStore` has
`unifiedContacts(matching:keysToFetch:)`, `unifiedContact(withIdentifier:keysToFetch:)`, `enumerateContacts(with:)`
with sorting and `mutableObjects`, `groups(matching:)`, `containers(matching:)`, `defaultContainerIdentifier()` and
`execute(_:)` with a `CNSaveRequest`. A save request adds, updates and deletes contacts and groups and adds and removes
group members, all in one `ContentProviderOperation` batch. The predicates (`predicateForContacts(matchingName:)`,
`withIdentifiers:`, `matching:` for a phone number, `matchingEmailAddress:`, `inGroupWithIdentifier:` and
`inContainerWithIdentifier:`) are answered by the provider.

<details>
<summary>More about Contacts and ContactsUI</summary>

- **Contacts:** `CNContact` and `CNMutableContact` have every property iOS has: names and phonetic names, organization,
  job and department, birthday and dates, image data and thumbnails, phone numbers, email, postal and web addresses,
  relations, instant messaging and social profiles, the note and `contactType`. A property that wasn't fetched reads as
  empty where iOS raises; `isKeyAvailable(_:)` tells which were fetched. The standard labels are there too, all 216 relation labels included.
- **Formatting:** `CNContactFormatter` writes full and phonetic names, putting the family name first, with no space,
  for Chinese, Japanese and Korean names. It also writes attributed strings. `CNPostalAddressFormatter` writes
  attributed strings as well.
- **vCards:** `CNContactVCardSerialization` writes vCard 3.0 and reads 2.1, 3.0 and 4.0.
- **Errors and access:** `CNError` has all its codes and user-info keys. `CNContactsUserDefaults` gives the sort
  order and country code. `CNContactStore.requestAccess(for:)` asks for `READ_CONTACTS` and `WRITE_CONTACTS`, and
  access is granted with `READ_CONTACTS`.
- **The account:** `CNContainer` is an account. The default container is the device's local one unless a CardDAV
  account exists. `CNGroup` is a contact group.

ContactsUI's `CNContactPickerViewController` opens the contacts app's picker (`ACTION_PICK` on
`ContactsContract.Contacts`) and hands the delegate a `CNContact`. Its identifier is the provider's lookup key. Its
labels are mapped to Contacts' (`mobile` to `CNLabelPhoneNumberMobile`, and so on).

`CNContactViewController` draws a contact's card in the app: the name (or `alternateName`), `message`, nickname and
organization, then the phone numbers, email, web and postal addresses (`displayedPropertyKeys` picks which). With
`allowsActions` a tap calls (`tel:`), mails (`mailto:`), opens the web address or shows the postal address in a maps
app (`geo:`); `highlightProperty(withKey:identifier:)` selects a value. Saving goes through the contacts app's
editor, filled in with the contact's fields: `init(forNewContact:)` opens it (`ACTION_INSERT`) as the card appears,
an `init(forUnknownContact:)` card has Create New Contact and Add to Existing Contact (`ACTION_INSERT_OR_EDIT`), and
with `allowsEditing` a contact from the provider (one the picker or the editor gave) has an Edit button
(`ACTION_EDIT` on its lookup key). The delegate's `contactViewController(_:didCompleteWith:)` gets the saved contact,
or nil when a new contact was cancelled. `descriptorForRequiredKeys()` lists the keys the card reads, and
`UIApplicationShortcutIcon(contact:)` is the contact icon.

</details>

<details>
<summary>Limits (12 items)</summary>

- **The card's editor reports what it can.** With `READ_CONTACTS` the saved contact is read back with all its fields;
  without it the delegate gets the contact as it was given. Contacts apps that end without reporting a save, or a
  contact app that ignores `finishActivityOnSaveCompleted` and is left with Back, report a cancel. A contact the app
  made (its identifier is a UUID) has no Edit button, as it isn't in the provider. `contactStore`,
  `shouldShowLinkedContacts` and pictures aren't used. `parentGroup`, `parentContainer` and
  `contactViewController(_:shouldPerformDefaultActionFor:)` aren't written yet.
- **Saving needs `WRITE_CONTACTS`.** Without the permission, or without the platform's services, a fetch or save
  throws `CNError.authorizationDenied` (`.communicationError` without services). An identifier the provider doesn't
  know throws `.recordDoesNotExist`, and another provider failure throws `.dataAccessError`.
- **Fields Android doesn't keep.** Social profiles, a non-Gregorian birthday and `contactType` aren't stored. A
  relation, IM service or date label without an Android type is saved as a custom label.
- **Change history.** `CNChangeHistoryFetchRequest` and its events are there, but the store reports no history.
  `currentHistoryToken` only changes when the contacts do. `CNContactStoreDidChange` is posted after the app's own
  saves, not when another app edits a contact.
- **Key descriptors.** `CNKeyDescriptor` is a plain protocol that `String` and `NSString` conform to, so the key
  constants work without `as CNKeyDescriptor`.
- **One contact at a time.** A delegate with only `contactPicker(_:didSelect:)` for several contacts gets the one picked.
  Without `READ_CONTACTS` the picked contact has only its display name, split at its last space into the given and
  family names.
- **Properties come from the picked contact.** Android's picker picks a contact, not one of its values. A delegate
  with only `contactPicker(_:didSelect:)` for a `CNContactProperty` (or for several) gets the first value of the
  first key in `displayedPropertyKeys` (phone numbers, email, postal and web addresses when it's nil) that
  `predicateForSelectionOfProperty` accepts; a contact with no such value cancels the picker.
  `predicateForEnablingContact` and `predicateForSelectionOfContact` are kept and not used.
- **Authorization.** Without the platform's services it's `.restricted`. Android doesn't say whether a permission it
  no longer asks for was denied for good. That reads as `.notDetermined`, and asking again is denied at once.
  Completions run on the main thread.
- **Web address labels.** Android's homepage type becomes `CNLabelURLAddressHomePage` and home and work become
  `CNLabelHome` and `CNLabelWork`. A custom label is kept. Blog, profile, FTP and other become `CNLabelOther`.
- **One address layout.** `CNPostalAddressFormatter` puts the street first, then the city, state and postal code
  on one line, then the country, whatever the country.
- **Unavailable on Android:** `ContactAccessButton`, and the `contactAccessButtonCaption(_:)`,
  `contactAccessButtonStyle(_:)` and `contactAccessPicker(isPresented:completionHandler:)` view modifiers. They add
  contacts to iOS's limited contacts access, and Android grants `READ_CONTACTS` for all contacts or none.
- **Delegates are `NSObjectProtocol`s,** as on iOS: conform with an `NSObject` subclass, such as a view controller.

</details>

## EventKit and EventKitUI

The event store, events, calendars, alarms and recurrence over Android's calendar provider, and the event view
controllers.

<details>
<summary>More about EventKit and EventKitUI</summary>

EventKit has `EKEventStore` with its authorization (`requestFullAccessToEvents`, `requestWriteOnlyAccessToEvents`, both
with completions and `async`), its sources and calendars, queries, and `save` and `remove` for events and calendars;
`EKEvent` (title, start and end, all day, time zone, location and `structuredLocation`, notes, URL, availability,
status, organizer, attendees, alarms, a recurrence rule, occurrences); `EKCalendar` and `EKSource`; `EKAlarm`,
`EKRecurrenceRule` with its days, end and positions, `EKParticipant`; the virtual conference value classes; and
`EKError` with every code. Saving an event adds it to the calendar provider (`CalendarContract.Events`) in its
calendar, or in the first writable primary calendar, and gives it the provider's ID as `eventIdentifier`. Saving it
again updates it. EventKitUI's `EKEventEditViewController` opens the calendar app's editor for a new event
(`ACTION_INSERT` with the event's title, times, time zone, location, and notes and URL as the description). A new
event without a calendar gets the delegate's `eventEditViewControllerDefaultCalendar(forNewEvents:)`, passed to the
editor as `CALENDAR_ID`.

`EKCalendarChooser` lists the store's calendars in the app (all, or `writableCalendarsOnly`), with each one's color and
a check on those picked, one at a time (`.single`) or several (`.multiple`). Push it or present it in a navigation
controller: `showsDoneButton` and `showsCancelButton` put Done and Cancel in its navigation item, and its delegate hears
those and each change of `selectedCalendars`. `EKEventViewController` shows an event's title, location, dates (in the
event's time zone), calendar, URL and notes; as a navigation controller's first screen it has Done, and with
`allowsEditing` a saved event has Delete Event, which asks, removes it from the calendar provider and reports
`.deleted`. `EKUI_IS_IOS` is 1, `EKUI_IS_SIMULATOR` is 0, and `EventKitUIBundle()` is the app's bundle.

Reading and the extra fields go through UIKitPlatform's `CalendarEventQuerying`
([CalendarEvents.swift](../../Sources/UIKitPlatform/CalendarEvents.swift)), which NDKPlatform's system-apps service provides
with [CalendarEventsBridge.java](../../Android/java/com/soumyamahunt/androidkit/CalendarEventsBridge.java):

- **Queries.** `predicateForEvents(withStart:end:calendars:)` reads `CalendarContract.Instances`, so a repeating
  event gives one `EKEvent` per occurrence in the range, each with its `occurrenceDate`. `events(matching:)` sorts
  them by start; `enumerateEvents` stops when the block sets its flag. The predicate also works with
  `NSPredicate.evaluate(with:)` on an event. `event(withIdentifier:)`, `calendarItem(withIdentifier:)` and
  `calendarItems(withExternalIdentifier:)` (the provider's `UID_2445`, else the event's ID) look events up.
- **Recurrence** is the event's `RRULE`: frequency, interval, days of the week (with their week numbers), days of the
  month and year, weeks, months, set positions, and an end date or count, written and read back. Saving a repeating
  event stores a `DURATION` in place of its end, as the provider wants.
- **Alarms** are the event's `CalendarContract.Reminders` (alert method), in whole minutes before the start; an
  absolute date becomes the minutes before the start it gives.
- **Occurrences.** Saving one occurrence with `.thisEvent` adds an exception (`CONTENT_EXCEPTION_URI`), which reads
  back with `isDetached`; removing one leaves it out of the series. Either way the occurrence's original date goes
  into the series' `EXDATE`, as the provider links exceptions to their series only through sync IDs, which local
  events lack. `.futureEvents` on an occurrence changes or removes the series.
- **Availability and status** map to `AVAILABILITY` (busy, free, tentative) and `STATUS`; attendees, the organizer and
  their roles, types and statuses come from `CalendarContract.Attendees`.
- **Calendars.** `EKSource`s are the provider's accounts, plus a local one. `saveCalendar` and `removeCalendar` work
  on calendars in the local source, which are the app's own: they're added as a sync adapter under the local account
  type with the app's package name as the account name. Other accounts' calendars are `isImmutable`, and changing
  them throws `EKError.Code.calendarIsImmutable`. A calendar's type is `.local`, `.calDAV`, `.exchange`,
  `.subscription` or `.birthday`, guessed from its account type.
- **Changes.** The store posts `EKEventStoreChanged` (and the `EKEventStore.EventStoreChanged` main-actor message)
  after its own saves and removes.

</details>

<details>
<summary>Limits (11 items)</summary>

- **The editor's result is a guess.** Calendar apps don't report whether they saved. With `READ_CALENDAR`, the
  controller looks for an event added while the editor was up, with the same title and start, or the newest one if the
  user changed them. It reports `.saved` if there is one and the event gets its identifier, otherwise `.canceled`.
  Without the permission it reports `.saved`. An event the editor saved is already in the calendar, so
  `EKEventStore.save` does nothing for it. The editor only adds events: it can't edit or delete one. Calendar apps
  that don't read `CALENDAR_ID` start in their own default calendar.
- **The chooser and the viewer are drawn by AndroidKit,** not the calendar app. The chooser reads the calendars when
  its view loads, so ask for access first: without `READ_CALENDAR` its list is empty, as it is for reminders. The
  viewer has no Edit button and no day preview (`allowsCalendarPreview` is kept), and as there are no invitations it
  never reports `.responded`.
- **Write-only access asks for both permissions.** Adding an event needs reading which calendars there are, so
  `requestWriteOnlyAccessToEvents` asks for `READ_CALENDAR` and `WRITE_CALENDAR`, as full access does. They're one
  permission group, so it's one dialog. `.writeOnly` is reported when only `WRITE_CALENDAR` is granted.
- **Authorization.** Without the platform's services, and always for reminders, it's `.restricted`. A permission
  Android no longer asks for reads `.notDetermined`, as in Contacts, and completions run on the main thread. A decline
  is `false` with no error, as on iOS; without the services the completion also gets `EKError.Code.eventStoreNotAuthorized`.
- **All-day events are stored on UTC days.** The calendar provider keeps all-day events at UTC midnights, so `save`
  stores one from the UTC midnight of its first day to the one after its last, the days read in the event's time
  zone (the device's when it has none). The start and end times within those days are dropped; reading one back
  gives local midnights.
- **One recurrence rule, minute alarms.** Only the first recurrence rule is saved (iOS also keeps one). Alarms are
  rounded to whole minutes and an alarm after the start is stored at the start; proximity alarms throw
  `EKError.Code.alarmProximityNotSupported`.
- **Changes made elsewhere aren't noticed.** `EKEventStoreChanged` comes only for changes made through a store in this
  process, not for the calendar app's or a sync's. `refresh()` reloads an event from the provider, and
  `refreshSourcesIfNecessary()` does nothing. `commit()` and `reset()` do nothing, as every change is made at once.
- **Read-only details.** Attendees and the organizer are read, not written. `creationDate` and `lastModifiedDate` are
  nil, and `birthdayContactIdentifier` is nil. A structured location keeps its title only (Android has a location
  text field), and its `geoLocation` and `radius` aren't stored. Android's events have no URL field, so the URL goes on
  its own line at the end of the description, and comes back from it.
- **Still stubs:** `EKStructuredLocation(mapItem:)` (which needs MapKit), `EKParticipant.contactPredicate` and the
  Address Book forms.
- **Unavailable on Android:** reminders (`EKReminder` and the store's reminder fetches, predicates, saves and access
  request), as Android has no reminders store, and `EKVirtualConferenceProvider`, an iOS app extension point. They're
  marked `@available(Android, unavailable)`.
- **Delegates are `NSObjectProtocol`s,** as on iOS: conform with an `NSObject` subclass, such as a view controller.

</details>
