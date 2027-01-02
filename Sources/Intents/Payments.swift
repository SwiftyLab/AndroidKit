// SiriKit's payments domain: sending and requesting payments, accounts, bills and transfers.
// The types hold what they're made with. Android has no Siri: nothing sends these intents, so an app or a test
// calls its handlers itself.

import Foundation

/// The possible account type values.
public enum INAccountType: Int, @unchecked Sendable {
    case unknown = 0
    case checking = 1
    case credit = 2
    case debit = 3
    case investment = 4
    case mortgage = 5
    case prepaid = 6
    case saving = 7
}

/// What a handler decided about an account type parameter.
open class INAccountTypeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedAccountType: INAccountType) -> Self {
        make(.success, [resolvedAccountType])
    }

    open class func confirmationRequired(with accountTypeToConfirm: INAccountType) -> Self {
        make(.confirmationRequired, [accountTypeToConfirm])
    }
}

/// The possible amount type values.
public enum INAmountType: Int, @unchecked Sendable {
    case unknown = 0
    case minimumDue = 1
    case amountDue = 2
    case currentBalance = 3
    case maximumTransferAmount = 4
    case minimumTransferAmount = 5
    case statementBalance = 6
}

/// A balance amount, as intents carry it.
open class INBalanceAmount: NSObject, @unchecked Sendable {
    open internal(set) var amount: NSDecimalNumber?
    open internal(set) var balanceType: INBalanceType = .unknown
    open internal(set) var currencyCode: String?

    override init() {
        super.init()
    }

    public init?(amount: NSDecimalNumber, balanceType: INBalanceType) {
        super.init()
        self.amount = amount
        self.balanceType = balanceType
    }

    public init(amount: NSDecimalNumber, currencyCode: String) {
        super.init()
        self.amount = amount
        self.currencyCode = currencyCode
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INBalanceAmount else { return false }
        return amount == other.amount
            && balanceType == other.balanceType
            && currencyCode == other.currencyCode
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(balanceType)
        hasher.combine(currencyCode)
        return hasher.finalize()
    }
}

/// The possible balance type values.
public enum INBalanceType: Int, @unchecked Sendable {
    case unknown = 0
    case money = 1
    case points = 2
    case miles = 3
}

/// What a handler decided about a balance type parameter.
open class INBalanceTypeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedBalanceType: INBalanceType) -> Self {
        make(.success, [resolvedBalanceType])
    }

    open class func confirmationRequired(with balanceTypeToConfirm: INBalanceType) -> Self {
        make(.confirmationRequired, [balanceTypeToConfirm])
    }
}

/// A bill details, as intents carry it.
@available(*, deprecated)
open class INBillDetails: NSObject, @unchecked Sendable {
    var _billPayee: INBillPayee?
    open var billPayee: INBillPayee? {
        get { _billPayee }
        set { _billPayee = newValue }
    }
    var _amountDue: INCurrencyAmount?
    open var amountDue: INCurrencyAmount? {
        get { _amountDue }
        set { _amountDue = newValue }
    }
    var _minimumDue: INCurrencyAmount?
    open var minimumDue: INCurrencyAmount? {
        get { _minimumDue }
        set { _minimumDue = newValue }
    }
    var _lateFee: INCurrencyAmount?
    open var lateFee: INCurrencyAmount? {
        get { _lateFee }
        set { _lateFee = newValue }
    }
    var _dueDate: DateComponents?
    open var dueDate: DateComponents? {
        get { _dueDate }
        set { _dueDate = newValue }
    }
    var _paymentDate: DateComponents?
    open var paymentDate: DateComponents? {
        get { _paymentDate }
        set { _paymentDate = newValue }
    }
    var _billType: INBillType = .unknown
    open var billType: INBillType {
        get { _billType }
        set { _billType = newValue }
    }
    var _paymentStatus: INPaymentStatus = .unknown
    open var paymentStatus: INPaymentStatus {
        get { _paymentStatus }
        set { _paymentStatus = newValue }
    }

    override init() {
        super.init()
    }

    public init?(
        billType: INBillType, paymentStatus: INPaymentStatus, billPayee: INBillPayee?, amountDue: INCurrencyAmount?,
        minimumDue: INCurrencyAmount?, lateFee: INCurrencyAmount?, dueDate: DateComponents?,
        paymentDate: DateComponents?
    ) {
        super.init()
        self._billType = billType
        self._paymentStatus = paymentStatus
        self._billPayee = billPayee
        self._amountDue = amountDue
        self._minimumDue = minimumDue
        self._lateFee = lateFee
        self._dueDate = dueDate
        self._paymentDate = paymentDate
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INBillDetails else { return false }
        return _billPayee == other._billPayee
            && _amountDue == other._amountDue
            && _minimumDue == other._minimumDue
            && _lateFee == other._lateFee
            && _dueDate == other._dueDate
            && _paymentDate == other._paymentDate
            && _billType == other._billType
            && _paymentStatus == other._paymentStatus
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(_billType)
        hasher.combine(_paymentStatus)
        return hasher.finalize()
    }
}

/// A bill payee, as intents carry it.
@available(*, deprecated)
open class INBillPayee: NSObject, @unchecked Sendable {
    var _nickname: INSpeakableString?
    open var nickname: INSpeakableString? { _nickname }
    var _accountNumber: String?
    open var accountNumber: String? { _accountNumber }
    var _organizationName: INSpeakableString?
    open var organizationName: INSpeakableString? { _organizationName }

    override init() {
        super.init()
    }

    public init?(nickname: INSpeakableString, number: String?, organizationName: INSpeakableString?) {
        super.init()
        self._nickname = nickname
        self._accountNumber = number
        self._organizationName = organizationName
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INBillPayee else { return false }
        return _nickname == other._nickname
            && _accountNumber == other._accountNumber
            && _organizationName == other._organizationName
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(_accountNumber)
        return hasher.finalize()
    }
}

/// What a handler decided about a bill payee parameter.
@available(*, deprecated)
open class INBillPayeeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedBillPayee: INBillPayee) -> Self {
        make(.success, [resolvedBillPayee])
    }

    open class func disambiguation(with billPayeesToDisambiguate: [INBillPayee]) -> Self {
        make(.disambiguation, billPayeesToDisambiguate)
    }

    open class func confirmationRequired(with billPayeeToConfirm: INBillPayee?) -> Self {
        make(.confirmationRequired, billPayeeToConfirm.map { [$0] } ?? [])
    }
}

/// The possible bill type values.
@available(*, deprecated)
public enum INBillType: Int, @unchecked Sendable {
    case unknown = 0
    case autoInsurance = 1
    case cable = 2
    case carLease = 3
    case carLoan = 4
    case creditCard = 5
    case electricity = 6
    case gas = 7
    case garbageAndRecycling = 8
    case healthInsurance = 9
    case homeInsurance = 10
    case internet = 11
    case lifeInsurance = 12
    case mortgage = 13
    case musicStreaming = 14
    case phone = 15
    case rent = 16
    case sewer = 17
    case studentLoan = 18
    case trafficTicket = 19
    case tuition = 20
    case utilities = 21
    case water = 22
}

/// What a handler decided about a bill type parameter.
@available(*, deprecated)
open class INBillTypeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedBillType: INBillType) -> Self {
        make(.success, [resolvedBillType])
    }

    open class func confirmationRequired(with billTypeToConfirm: INBillType) -> Self {
        make(.confirmationRequired, [billTypeToConfirm])
    }
}

/// A currency amount, as intents carry it.
open class INCurrencyAmount: NSObject, @unchecked Sendable {
    open internal(set) var amount: NSDecimalNumber?
    open internal(set) var currencyCode: String?

    override init() {
        super.init()
    }

    public init(amount: NSDecimalNumber, currencyCode: String) {
        super.init()
        self.amount = amount
        self.currencyCode = currencyCode
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INCurrencyAmount else { return false }
        return amount == other.amount
            && currencyCode == other.currencyCode
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(currencyCode)
        return hasher.finalize()
    }
}

/// What a handler decided about a currency amount parameter.
open class INCurrencyAmountResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedCurrencyAmount: INCurrencyAmount) -> Self {
        make(.success, [resolvedCurrencyAmount])
    }

    open class func disambiguation(with currencyAmountsToDisambiguate: [INCurrencyAmount]) -> Self {
        make(.disambiguation, currencyAmountsToDisambiguate)
    }

    open class func confirmationRequired(with currencyAmountToConfirm: INCurrencyAmount?) -> Self {
        make(.confirmationRequired, currencyAmountToConfirm.map { [$0] } ?? [])
    }
}

/// Asks the app to pay bill.
@available(*, deprecated)
open class INPayBillIntent: INIntent, @unchecked Sendable {
    var _billPayee: INBillPayee?
    open var billPayee: INBillPayee? { _billPayee }
    var _fromAccount: INPaymentAccount?
    open var fromAccount: INPaymentAccount? { _fromAccount }
    var _transactionAmount: INPaymentAmount?
    open var transactionAmount: INPaymentAmount? { _transactionAmount }
    var _transactionScheduledDate: INDateComponentsRange?
    open var transactionScheduledDate: INDateComponentsRange? { _transactionScheduledDate }
    var _transactionNote: String?
    open var transactionNote: String? { _transactionNote }
    var _billType: INBillType = .unknown
    open var billType: INBillType { _billType }
    var _dueDate: INDateComponentsRange?
    open var dueDate: INDateComponentsRange? { _dueDate }

    public override init() {
        super.init()
    }

    public init(
        billPayee: INBillPayee?, from fromAccount: INPaymentAccount?, transactionAmount: INPaymentAmount?,
        transactionScheduledDate: INDateComponentsRange?, transactionNote: String?, billType: INBillType,
        dueDate: INDateComponentsRange?
    ) {
        super.init()
        self._billPayee = billPayee
        self._fromAccount = fromAccount
        self._transactionAmount = transactionAmount
        self._transactionScheduledDate = transactionScheduledDate
        self._transactionNote = transactionNote
        self._billType = billType
        self._dueDate = dueDate
    }
}

/// Handles `INPayBillIntent`.
@available(*, deprecated)
public protocol INPayBillIntentHandling: NSObjectProtocol {
    func handle(intent: INPayBillIntent, completion: @escaping @Sendable (INPayBillIntentResponse) -> Void)
    func handle(intent: INPayBillIntent) async -> INPayBillIntentResponse
    func confirm(intent: INPayBillIntent, completion: @escaping @Sendable (INPayBillIntentResponse) -> Void)
    func confirm(intent: INPayBillIntent) async -> INPayBillIntentResponse
    func resolveBillPayee(
        for intent: INPayBillIntent, with completion: @escaping @Sendable (INBillPayeeResolutionResult) -> Void
    )
    func resolveBillPayee(for intent: INPayBillIntent) async -> INBillPayeeResolutionResult
    func resolveFromAccount(
        for intent: INPayBillIntent, with completion: @escaping @Sendable (INPaymentAccountResolutionResult) -> Void
    )
    func resolveFromAccount(for intent: INPayBillIntent) async -> INPaymentAccountResolutionResult
    func resolveTransactionAmount(
        for intent: INPayBillIntent, with completion: @escaping @Sendable (INPaymentAmountResolutionResult) -> Void
    )
    func resolveTransactionAmount(for intent: INPayBillIntent) async -> INPaymentAmountResolutionResult
    func resolveTransactionScheduledDate(
        for intent: INPayBillIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    )
    func resolveTransactionScheduledDate(for intent: INPayBillIntent) async -> INDateComponentsRangeResolutionResult
    func resolveTransactionNote(
        for intent: INPayBillIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    )
    func resolveTransactionNote(for intent: INPayBillIntent) async -> INStringResolutionResult
    func resolveBillType(
        for intent: INPayBillIntent, with completion: @escaping @Sendable (INBillTypeResolutionResult) -> Void
    )
    func resolveBillType(for intent: INPayBillIntent) async -> INBillTypeResolutionResult
    func resolveDueDate(
        for intent: INPayBillIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    )
    func resolveDueDate(for intent: INPayBillIntent) async -> INDateComponentsRangeResolutionResult
}

@available(*, deprecated)
extension INPayBillIntentHandling {
    public func handle(intent: INPayBillIntent) async -> INPayBillIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(intent: INPayBillIntent, completion: @escaping @Sendable (INPayBillIntentResponse) -> Void) {
        completion(INPayBillIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INPayBillIntent) async -> INPayBillIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveBillPayee(
        for intent: INPayBillIntent, with completion: @escaping @Sendable (INBillPayeeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveBillPayee(for intent: INPayBillIntent) async -> INBillPayeeResolutionResult {
        await awaitCompletion { resolveBillPayee(for: intent, with: $0) }
    }

    public func resolveFromAccount(
        for intent: INPayBillIntent, with completion: @escaping @Sendable (INPaymentAccountResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveFromAccount(for intent: INPayBillIntent) async -> INPaymentAccountResolutionResult {
        await awaitCompletion { resolveFromAccount(for: intent, with: $0) }
    }

    public func resolveTransactionAmount(
        for intent: INPayBillIntent, with completion: @escaping @Sendable (INPaymentAmountResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTransactionAmount(for intent: INPayBillIntent) async -> INPaymentAmountResolutionResult {
        await awaitCompletion { resolveTransactionAmount(for: intent, with: $0) }
    }

    public func resolveTransactionScheduledDate(
        for intent: INPayBillIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTransactionScheduledDate(
        for intent: INPayBillIntent
    ) async -> INDateComponentsRangeResolutionResult
    {
        await awaitCompletion { resolveTransactionScheduledDate(for: intent, with: $0) }
    }

    public func resolveTransactionNote(
        for intent: INPayBillIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTransactionNote(for intent: INPayBillIntent) async -> INStringResolutionResult {
        await awaitCompletion { resolveTransactionNote(for: intent, with: $0) }
    }

    public func resolveBillType(
        for intent: INPayBillIntent, with completion: @escaping @Sendable (INBillTypeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveBillType(for intent: INPayBillIntent) async -> INBillTypeResolutionResult {
        await awaitCompletion { resolveBillType(for: intent, with: $0) }
    }

    public func resolveDueDate(
        for intent: INPayBillIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveDueDate(for intent: INPayBillIntent) async -> INDateComponentsRangeResolutionResult {
        await awaitCompletion { resolveDueDate(for: intent, with: $0) }
    }
}

/// The reply to `INPayBillIntent`, with its result code.
@available(*, deprecated)
open class INPayBillIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INPayBillIntentResponseCode = .unspecified
    open var code: INPayBillIntentResponseCode { _code }
    var _fromAccount: INPaymentAccount?
    open var fromAccount: INPaymentAccount? {
        get { _fromAccount }
        set { _fromAccount = newValue }
    }
    var _billDetails: INBillDetails?
    open var billDetails: INBillDetails? {
        get { _billDetails }
        set { _billDetails = newValue }
    }
    var _transactionAmount: INPaymentAmount?
    open var transactionAmount: INPaymentAmount? {
        get { _transactionAmount }
        set { _transactionAmount = newValue }
    }
    var _transactionScheduledDate: INDateComponentsRange?
    open var transactionScheduledDate: INDateComponentsRange? {
        get { _transactionScheduledDate }
        set { _transactionScheduledDate = newValue }
    }
    var _transactionNote: String?
    open var transactionNote: String? {
        get { _transactionNote }
        set { _transactionNote = newValue }
    }

    override init() {
        super.init()
    }

    public init(code: INPayBillIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INPayBillIntentResponse`.
@available(*, deprecated)
public enum INPayBillIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureCredentialsUnverified = 6
    case failureInsufficientFunds = 7
}

/// A payment account, as intents carry it.
open class INPaymentAccount: NSObject, @unchecked Sendable {
    open internal(set) var nickname: INSpeakableString?
    open internal(set) var accountNumber: String?
    open internal(set) var accountType: INAccountType = .unknown
    open internal(set) var organizationName: INSpeakableString?
    open internal(set) var balance: INBalanceAmount?
    open internal(set) var secondaryBalance: INBalanceAmount?

    override init() {
        super.init()
    }

    public init(
        nickname: INSpeakableString, number: String?, accountType: INAccountType, organizationName: INSpeakableString?,
        balance: INBalanceAmount?, secondaryBalance: INBalanceAmount?
    ) {
        super.init()
        self.nickname = nickname
        self.accountNumber = number
        self.accountType = accountType
        self.organizationName = organizationName
        self.balance = balance
        self.secondaryBalance = secondaryBalance
    }

    @available(*, deprecated)
    public init?(
        nickname: INSpeakableString, number: String?, accountType: INAccountType, organizationName: INSpeakableString?
    ) {
        super.init()
        self.nickname = nickname
        self.accountNumber = number
        self.accountType = accountType
        self.organizationName = organizationName
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INPaymentAccount else { return false }
        return nickname == other.nickname
            && accountNumber == other.accountNumber
            && accountType == other.accountType
            && organizationName == other.organizationName
            && balance == other.balance
            && secondaryBalance == other.secondaryBalance
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(accountNumber)
        hasher.combine(accountType)
        return hasher.finalize()
    }
}

/// What a handler decided about a payment account parameter.
open class INPaymentAccountResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedPaymentAccount: INPaymentAccount) -> Self {
        make(.success, [resolvedPaymentAccount])
    }

    open class func disambiguation(with paymentAccountsToDisambiguate: [INPaymentAccount]) -> Self {
        make(.disambiguation, paymentAccountsToDisambiguate)
    }

    open class func confirmationRequired(with paymentAccountToConfirm: INPaymentAccount?) -> Self {
        make(.confirmationRequired, paymentAccountToConfirm.map { [$0] } ?? [])
    }
}

/// A payment amount, as intents carry it.
open class INPaymentAmount: NSObject, @unchecked Sendable {
    open internal(set) var amount: INCurrencyAmount?
    open internal(set) var amountType: INAmountType = .unknown

    override init() {
        super.init()
    }

    public init(amountType: INAmountType, amount: INCurrencyAmount) {
        super.init()
        self.amountType = amountType
        self.amount = amount
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INPaymentAmount else { return false }
        return amount == other.amount
            && amountType == other.amountType
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(amountType)
        return hasher.finalize()
    }
}

/// What a handler decided about a payment amount parameter.
open class INPaymentAmountResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedPaymentAmount: INPaymentAmount) -> Self {
        make(.success, [resolvedPaymentAmount])
    }

    open class func disambiguation(with paymentAmountsToDisambiguate: [INPaymentAmount]) -> Self {
        make(.disambiguation, paymentAmountsToDisambiguate)
    }

    open class func confirmationRequired(with paymentAmountToConfirm: INPaymentAmount?) -> Self {
        make(.confirmationRequired, paymentAmountToConfirm.map { [$0] } ?? [])
    }
}

/// A payment method, as intents carry it.
open class INPaymentMethod: NSObject, @unchecked Sendable {
    open internal(set) var type: INPaymentMethodType = .unknown
    open internal(set) var name: String?
    open internal(set) var icon: INImage?
    open internal(set) var identificationHint: String?

    override init() {
        super.init()
    }

    public init(type: INPaymentMethodType, name: String?, identificationHint: String?, icon: INImage?) {
        super.init()
        self.type = type
        self.name = name
        self.identificationHint = identificationHint
        self.icon = icon
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INPaymentMethod else { return false }
        return type == other.type
            && name == other.name
            && icon == other.icon
            && identificationHint == other.identificationHint
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(type)
        hasher.combine(name)
        hasher.combine(identificationHint)
        return hasher.finalize()
    }

    open class func applePay() -> Self {
        INPaymentMethod(type: .applePay, name: nil, identificationHint: nil, icon: nil) as! Self
    }
}

/// What a handler decided about a payment method parameter.
open class INPaymentMethodResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedPaymentMethod: INPaymentMethod) -> Self {
        make(.success, [resolvedPaymentMethod])
    }

    open class func disambiguation(with paymentMethodsToDisambiguate: [INPaymentMethod]) -> Self {
        make(.disambiguation, paymentMethodsToDisambiguate)
    }

    open class func confirmationRequired(with paymentMethodToConfirm: INPaymentMethod?) -> Self {
        make(.confirmationRequired, paymentMethodToConfirm.map { [$0] } ?? [])
    }
}

/// The possible payment method type values.
public enum INPaymentMethodType: Int, @unchecked Sendable {
    case unknown = 0
    case checking = 1
    case savings = 2
    case brokerage = 3
    case debit = 4
    case credit = 5
    case prepaid = 6
    case store = 7
    case applePay = 8
}

/// A payment record, as intents carry it.
open class INPaymentRecord: NSObject, @unchecked Sendable {
    open internal(set) var payee: INPerson?
    open internal(set) var payer: INPerson?
    open internal(set) var currencyAmount: INCurrencyAmount?
    open internal(set) var note: String?
    open internal(set) var status: INPaymentStatus = .unknown
    open internal(set) var paymentMethod: INPaymentMethod?
    open internal(set) var feeAmount: INCurrencyAmount?

    override init() {
        super.init()
    }

    public init?(
        payee: INPerson?, payer: INPerson?, currencyAmount: INCurrencyAmount?, paymentMethod: INPaymentMethod?,
        note: String?, status: INPaymentStatus, feeAmount: INCurrencyAmount?
    ) {
        super.init()
        self.payee = payee
        self.payer = payer
        self.currencyAmount = currencyAmount
        self.paymentMethod = paymentMethod
        self.note = note
        self.status = status
        self.feeAmount = feeAmount
    }

    public init?(
        payee: INPerson?, payer: INPerson?, currencyAmount: INCurrencyAmount?, paymentMethod: INPaymentMethod?,
        note: String?, status: INPaymentStatus
    ) {
        super.init()
        self.payee = payee
        self.payer = payer
        self.currencyAmount = currencyAmount
        self.paymentMethod = paymentMethod
        self.note = note
        self.status = status
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INPaymentRecord else { return false }
        return payee == other.payee
            && payer == other.payer
            && currencyAmount == other.currencyAmount
            && note == other.note
            && status == other.status
            && paymentMethod == other.paymentMethod
            && feeAmount == other.feeAmount
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(note)
        hasher.combine(status)
        return hasher.finalize()
    }
}

/// The possible payment status values.
public enum INPaymentStatus: Int, @unchecked Sendable {
    case unknown = 0
    case pending = 1
    case completed = 2
    case canceled = 3
    case failed = 4
    case unpaid = 5
}

/// What a handler decided about a payment status parameter.
open class INPaymentStatusResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedPaymentStatus: INPaymentStatus) -> Self {
        make(.success, [resolvedPaymentStatus])
    }

    open class func confirmationRequired(with paymentStatusToConfirm: INPaymentStatus) -> Self {
        make(.confirmationRequired, [paymentStatusToConfirm])
    }
}

/// A payments domain handling, as intents carry it.
@available(*, deprecated)
public protocol INPaymentsDomainHandling:
    INPayBillIntentHandling, INRequestPaymentIntentHandling, INSearchForAccountsIntentHandling,
    INSearchForBillsIntentHandling, INSendPaymentIntentHandling, INTransferMoneyIntentHandling
{
}

/// What a handler decided about a request payment currency amount parameter.
open class INRequestPaymentCurrencyAmountResolutionResult: INCurrencyAmountResolutionResult, @unchecked Sendable {
    public convenience init(currencyAmountResolutionResult: INCurrencyAmountResolutionResult) {
        self.init()
        outcome = currencyAmountResolutionResult.outcome
        values = currencyAmountResolutionResult.values
        reason = currencyAmountResolutionResult.reason
    }

    open class func unsupported(forReason reason: INRequestPaymentCurrencyAmountUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take a request payment currency amount value.
public enum INRequestPaymentCurrencyAmountUnsupportedReason: Int, @unchecked Sendable {
    case paymentsAmountBelowMinimum = 1
    case paymentsAmountAboveMaximum = 2
    case paymentsCurrencyUnsupported = 3
}

/// Asks the app to request payment.
open class INRequestPaymentIntent: INIntent, @unchecked Sendable {
    open internal(set) var payer: INPerson?
    open internal(set) var currencyAmount: INCurrencyAmount?
    open internal(set) var note: String?

    public override init() {
        super.init()
    }

    public init(payer: INPerson?, currencyAmount: INCurrencyAmount?, note: String?) {
        super.init()
        self.payer = payer
        self.currencyAmount = currencyAmount
        self.note = note
    }
}

/// Handles `INRequestPaymentIntent`.
public protocol INRequestPaymentIntentHandling: NSObjectProtocol {
    func handle(
        intent: INRequestPaymentIntent, completion: @escaping @Sendable (INRequestPaymentIntentResponse) -> Void
    )
    func handle(intent: INRequestPaymentIntent) async -> INRequestPaymentIntentResponse
    func confirm(
        intent: INRequestPaymentIntent, completion: @escaping @Sendable (INRequestPaymentIntentResponse) -> Void
    )
    func confirm(intent: INRequestPaymentIntent) async -> INRequestPaymentIntentResponse
    @available(*, deprecated)
    func resolvePayer(
        for intent: INRequestPaymentIntent, with completion: @escaping @Sendable (INPersonResolutionResult) -> Void
    )
    func resolvePayer(
        for intent: INRequestPaymentIntent,
        with completion: @escaping @Sendable (INRequestPaymentPayerResolutionResult) -> Void
    )
    func resolvePayer(for intent: INRequestPaymentIntent) async -> INRequestPaymentPayerResolutionResult
    @available(*, deprecated)
    func resolveCurrencyAmount(
        for intent: INRequestPaymentIntent,
        with completion: @escaping @Sendable (INCurrencyAmountResolutionResult) -> Void
    )
    func resolveCurrencyAmount(
        for intent: INRequestPaymentIntent,
        with completion: @escaping @Sendable (INRequestPaymentCurrencyAmountResolutionResult) -> Void
    )
    func resolveCurrencyAmount(
        for intent: INRequestPaymentIntent
    ) async -> INRequestPaymentCurrencyAmountResolutionResult
    func resolveNote(
        for intent: INRequestPaymentIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    )
    func resolveNote(for intent: INRequestPaymentIntent) async -> INStringResolutionResult
}

extension INRequestPaymentIntentHandling {
    public func handle(intent: INRequestPaymentIntent) async -> INRequestPaymentIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INRequestPaymentIntent, completion: @escaping @Sendable (INRequestPaymentIntentResponse) -> Void
    ) {
        completion(INRequestPaymentIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INRequestPaymentIntent) async -> INRequestPaymentIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    @available(*, deprecated)
    public func resolvePayer(
        for intent: INRequestPaymentIntent, with completion: @escaping @Sendable (INPersonResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePayer(
        for intent: INRequestPaymentIntent,
        with completion: @escaping @Sendable (INRequestPaymentPayerResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePayer(for intent: INRequestPaymentIntent) async -> INRequestPaymentPayerResolutionResult {
        await awaitCompletion { resolvePayer(for: intent, with: $0) }
    }

    @available(*, deprecated)
    public func resolveCurrencyAmount(
        for intent: INRequestPaymentIntent,
        with completion: @escaping @Sendable (INCurrencyAmountResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveCurrencyAmount(
        for intent: INRequestPaymentIntent,
        with completion: @escaping @Sendable (INRequestPaymentCurrencyAmountResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveCurrencyAmount(
        for intent: INRequestPaymentIntent
    ) async -> INRequestPaymentCurrencyAmountResolutionResult
    {
        await awaitCompletion { resolveCurrencyAmount(for: intent, with: $0) }
    }

    public func resolveNote(
        for intent: INRequestPaymentIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveNote(for intent: INRequestPaymentIntent) async -> INStringResolutionResult {
        await awaitCompletion { resolveNote(for: intent, with: $0) }
    }
}

/// The reply to `INRequestPaymentIntent`, with its result code.
open class INRequestPaymentIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INRequestPaymentIntentResponseCode = .unspecified
    open var paymentRecord: INPaymentRecord?

    override init() {
        super.init()
    }

    public init(code: INRequestPaymentIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INRequestPaymentIntentResponse`.
public enum INRequestPaymentIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureCredentialsUnverified = 6
    case failurePaymentsAmountBelowMinimum = 7
    case failurePaymentsAmountAboveMaximum = 8
    case failurePaymentsCurrencyUnsupported = 9
    case failureNoBankAccount = 10
    case failureNotEligible = 11
    case failureTermsAndConditionsAcceptanceRequired = 12
}

/// What a handler decided about a request payment payer parameter.
open class INRequestPaymentPayerResolutionResult: INPersonResolutionResult, @unchecked Sendable {
    public convenience init(personResolutionResult: INPersonResolutionResult) {
        self.init()
        outcome = personResolutionResult.outcome
        values = personResolutionResult.values
        reason = personResolutionResult.reason
    }

    open class func unsupported(forReason reason: INRequestPaymentPayerUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take a request payment payer value.
public enum INRequestPaymentPayerUnsupportedReason: Int, @unchecked Sendable {
    case credentialsUnverified = 1
    case noAccount = 2
    case noValidHandle = 3
}

/// Asks the app to search for accounts.
open class INSearchForAccountsIntent: INIntent, @unchecked Sendable {
    open internal(set) var accountNickname: INSpeakableString?
    open internal(set) var accountType: INAccountType = .unknown
    open internal(set) var organizationName: INSpeakableString?
    open internal(set) var requestedBalanceType: INBalanceType = .unknown

    public override init() {
        super.init()
    }

    public init(
        accountNickname: INSpeakableString?, accountType: INAccountType, organizationName: INSpeakableString?,
        requestedBalanceType: INBalanceType
    ) {
        super.init()
        self.accountNickname = accountNickname
        self.accountType = accountType
        self.organizationName = organizationName
        self.requestedBalanceType = requestedBalanceType
    }
}

/// Handles `INSearchForAccountsIntent`.
public protocol INSearchForAccountsIntentHandling: NSObjectProtocol {
    func handle(
        intent: INSearchForAccountsIntent, completion: @escaping @Sendable (INSearchForAccountsIntentResponse) -> Void
    )
    func handle(intent: INSearchForAccountsIntent) async -> INSearchForAccountsIntentResponse
    func confirm(
        intent: INSearchForAccountsIntent, completion: @escaping @Sendable (INSearchForAccountsIntentResponse) -> Void
    )
    func confirm(intent: INSearchForAccountsIntent) async -> INSearchForAccountsIntentResponse
    func resolveAccountNickname(
        for intent: INSearchForAccountsIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveAccountNickname(for intent: INSearchForAccountsIntent) async -> INSpeakableStringResolutionResult
    func resolveAccountType(
        for intent: INSearchForAccountsIntent,
        with completion: @escaping @Sendable (INAccountTypeResolutionResult) -> Void
    )
    func resolveAccountType(for intent: INSearchForAccountsIntent) async -> INAccountTypeResolutionResult
    func resolveOrganizationName(
        for intent: INSearchForAccountsIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveOrganizationName(for intent: INSearchForAccountsIntent) async -> INSpeakableStringResolutionResult
    func resolveRequestedBalanceType(
        for intent: INSearchForAccountsIntent,
        with completion: @escaping @Sendable (INBalanceTypeResolutionResult) -> Void
    )
    func resolveRequestedBalanceType(for intent: INSearchForAccountsIntent) async -> INBalanceTypeResolutionResult
}

extension INSearchForAccountsIntentHandling {
    public func handle(intent: INSearchForAccountsIntent) async -> INSearchForAccountsIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSearchForAccountsIntent, completion: @escaping @Sendable (INSearchForAccountsIntentResponse) -> Void
    ) {
        completion(INSearchForAccountsIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSearchForAccountsIntent) async -> INSearchForAccountsIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveAccountNickname(
        for intent: INSearchForAccountsIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveAccountNickname(
        for intent: INSearchForAccountsIntent
    ) async -> INSpeakableStringResolutionResult
    {
        await awaitCompletion { resolveAccountNickname(for: intent, with: $0) }
    }

    public func resolveAccountType(
        for intent: INSearchForAccountsIntent,
        with completion: @escaping @Sendable (INAccountTypeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveAccountType(for intent: INSearchForAccountsIntent) async -> INAccountTypeResolutionResult {
        await awaitCompletion { resolveAccountType(for: intent, with: $0) }
    }

    public func resolveOrganizationName(
        for intent: INSearchForAccountsIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveOrganizationName(
        for intent: INSearchForAccountsIntent
    ) async -> INSpeakableStringResolutionResult
    {
        await awaitCompletion { resolveOrganizationName(for: intent, with: $0) }
    }

    public func resolveRequestedBalanceType(
        for intent: INSearchForAccountsIntent,
        with completion: @escaping @Sendable (INBalanceTypeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveRequestedBalanceType(
        for intent: INSearchForAccountsIntent
    ) async -> INBalanceTypeResolutionResult
    {
        await awaitCompletion { resolveRequestedBalanceType(for: intent, with: $0) }
    }
}

/// The reply to `INSearchForAccountsIntent`, with its result code.
open class INSearchForAccountsIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INSearchForAccountsIntentResponseCode = .unspecified
    open var accounts: [INPaymentAccount]?

    override init() {
        super.init()
    }

    public init(code: INSearchForAccountsIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSearchForAccountsIntentResponse`.
public enum INSearchForAccountsIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureCredentialsUnverified = 6
    case failureAccountNotFound = 7
    case failureTermsAndConditionsAcceptanceRequired = 8
    case failureNotEligible = 9
}

/// Asks the app to search for bills.
@available(*, deprecated)
open class INSearchForBillsIntent: INIntent, @unchecked Sendable {
    var _billPayee: INBillPayee?
    open var billPayee: INBillPayee? { _billPayee }
    var _paymentDateRange: INDateComponentsRange?
    open var paymentDateRange: INDateComponentsRange? { _paymentDateRange }
    var _billType: INBillType = .unknown
    open var billType: INBillType { _billType }
    var _status: INPaymentStatus = .unknown
    open var status: INPaymentStatus { _status }
    var _dueDateRange: INDateComponentsRange?
    open var dueDateRange: INDateComponentsRange? { _dueDateRange }

    public override init() {
        super.init()
    }

    public init(
        billPayee: INBillPayee?, paymentDateRange: INDateComponentsRange?, billType: INBillType,
        status: INPaymentStatus, dueDateRange: INDateComponentsRange?
    ) {
        super.init()
        self._billPayee = billPayee
        self._paymentDateRange = paymentDateRange
        self._billType = billType
        self._status = status
        self._dueDateRange = dueDateRange
    }
}

/// Handles `INSearchForBillsIntent`.
@available(*, deprecated)
public protocol INSearchForBillsIntentHandling: NSObjectProtocol {
    func handle(
        intent: INSearchForBillsIntent, completion: @escaping @Sendable (INSearchForBillsIntentResponse) -> Void
    )
    func handle(intent: INSearchForBillsIntent) async -> INSearchForBillsIntentResponse
    func confirm(
        intent: INSearchForBillsIntent, completion: @escaping @Sendable (INSearchForBillsIntentResponse) -> Void
    )
    func confirm(intent: INSearchForBillsIntent) async -> INSearchForBillsIntentResponse
    func resolveBillPayee(
        for intent: INSearchForBillsIntent, with completion: @escaping @Sendable (INBillPayeeResolutionResult) -> Void
    )
    func resolveBillPayee(for intent: INSearchForBillsIntent) async -> INBillPayeeResolutionResult
    func resolvePaymentDateRange(
        for intent: INSearchForBillsIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    )
    func resolvePaymentDateRange(for intent: INSearchForBillsIntent) async -> INDateComponentsRangeResolutionResult
    func resolveBillType(
        for intent: INSearchForBillsIntent, with completion: @escaping @Sendable (INBillTypeResolutionResult) -> Void
    )
    func resolveBillType(for intent: INSearchForBillsIntent) async -> INBillTypeResolutionResult
    func resolveStatus(
        for intent: INSearchForBillsIntent,
        with completion: @escaping @Sendable (INPaymentStatusResolutionResult) -> Void
    )
    func resolveStatus(for intent: INSearchForBillsIntent) async -> INPaymentStatusResolutionResult
    func resolveDueDateRange(
        for intent: INSearchForBillsIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    )
    func resolveDueDateRange(for intent: INSearchForBillsIntent) async -> INDateComponentsRangeResolutionResult
}

@available(*, deprecated)
extension INSearchForBillsIntentHandling {
    public func handle(intent: INSearchForBillsIntent) async -> INSearchForBillsIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSearchForBillsIntent, completion: @escaping @Sendable (INSearchForBillsIntentResponse) -> Void
    ) {
        completion(INSearchForBillsIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSearchForBillsIntent) async -> INSearchForBillsIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveBillPayee(
        for intent: INSearchForBillsIntent, with completion: @escaping @Sendable (INBillPayeeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveBillPayee(for intent: INSearchForBillsIntent) async -> INBillPayeeResolutionResult {
        await awaitCompletion { resolveBillPayee(for: intent, with: $0) }
    }

    public func resolvePaymentDateRange(
        for intent: INSearchForBillsIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePaymentDateRange(
        for intent: INSearchForBillsIntent
    ) async -> INDateComponentsRangeResolutionResult
    {
        await awaitCompletion { resolvePaymentDateRange(for: intent, with: $0) }
    }

    public func resolveBillType(
        for intent: INSearchForBillsIntent, with completion: @escaping @Sendable (INBillTypeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveBillType(for intent: INSearchForBillsIntent) async -> INBillTypeResolutionResult {
        await awaitCompletion { resolveBillType(for: intent, with: $0) }
    }

    public func resolveStatus(
        for intent: INSearchForBillsIntent,
        with completion: @escaping @Sendable (INPaymentStatusResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveStatus(for intent: INSearchForBillsIntent) async -> INPaymentStatusResolutionResult {
        await awaitCompletion { resolveStatus(for: intent, with: $0) }
    }

    public func resolveDueDateRange(
        for intent: INSearchForBillsIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveDueDateRange(for intent: INSearchForBillsIntent) async -> INDateComponentsRangeResolutionResult {
        await awaitCompletion { resolveDueDateRange(for: intent, with: $0) }
    }
}

/// The reply to `INSearchForBillsIntent`, with its result code.
@available(*, deprecated)
open class INSearchForBillsIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INSearchForBillsIntentResponseCode = .unspecified
    open var code: INSearchForBillsIntentResponseCode { _code }
    var _bills: [INBillDetails]?
    open var bills: [INBillDetails]? {
        get { _bills }
        set { _bills = newValue }
    }

    override init() {
        super.init()
    }

    public init(code: INSearchForBillsIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSearchForBillsIntentResponse`.
@available(*, deprecated)
public enum INSearchForBillsIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureCredentialsUnverified = 6
    case failureBillNotFound = 7
}

/// What a handler decided about a send payment currency amount parameter.
open class INSendPaymentCurrencyAmountResolutionResult: INCurrencyAmountResolutionResult, @unchecked Sendable {
    public convenience init(currencyAmountResolutionResult: INCurrencyAmountResolutionResult) {
        self.init()
        outcome = currencyAmountResolutionResult.outcome
        values = currencyAmountResolutionResult.values
        reason = currencyAmountResolutionResult.reason
    }

    open class func unsupported(forReason reason: INSendPaymentCurrencyAmountUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take a send payment currency amount value.
public enum INSendPaymentCurrencyAmountUnsupportedReason: Int, @unchecked Sendable {
    case paymentsAmountBelowMinimum = 1
    case paymentsAmountAboveMaximum = 2
    case paymentsCurrencyUnsupported = 3
}

/// Asks the app to send payment.
open class INSendPaymentIntent: INIntent, @unchecked Sendable {
    open internal(set) var payee: INPerson?
    open internal(set) var currencyAmount: INCurrencyAmount?
    open internal(set) var note: String?

    public override init() {
        super.init()
    }

    public init(payee: INPerson?, currencyAmount: INCurrencyAmount?, note: String?) {
        super.init()
        self.payee = payee
        self.currencyAmount = currencyAmount
        self.note = note
    }
}

/// Handles `INSendPaymentIntent`.
public protocol INSendPaymentIntentHandling: NSObjectProtocol {
    func handle(intent: INSendPaymentIntent, completion: @escaping @Sendable (INSendPaymentIntentResponse) -> Void)
    func handle(intent: INSendPaymentIntent) async -> INSendPaymentIntentResponse
    func confirm(intent: INSendPaymentIntent, completion: @escaping @Sendable (INSendPaymentIntentResponse) -> Void)
    func confirm(intent: INSendPaymentIntent) async -> INSendPaymentIntentResponse
    @available(*, deprecated)
    func resolvePayee(
        for intent: INSendPaymentIntent, with completion: @escaping @Sendable (INPersonResolutionResult) -> Void
    )
    func resolvePayee(
        for intent: INSendPaymentIntent,
        with completion: @escaping @Sendable (INSendPaymentPayeeResolutionResult) -> Void
    )
    func resolvePayee(for intent: INSendPaymentIntent) async -> INSendPaymentPayeeResolutionResult
    @available(*, deprecated)
    func resolveCurrencyAmount(
        for intent: INSendPaymentIntent, with completion: @escaping @Sendable (INCurrencyAmountResolutionResult) -> Void
    )
    func resolveCurrencyAmount(
        for intent: INSendPaymentIntent,
        with completion: @escaping @Sendable (INSendPaymentCurrencyAmountResolutionResult) -> Void
    )
    func resolveCurrencyAmount(for intent: INSendPaymentIntent) async -> INSendPaymentCurrencyAmountResolutionResult
    func resolveNote(
        for intent: INSendPaymentIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    )
    func resolveNote(for intent: INSendPaymentIntent) async -> INStringResolutionResult
}

extension INSendPaymentIntentHandling {
    public func handle(intent: INSendPaymentIntent) async -> INSendPaymentIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSendPaymentIntent, completion: @escaping @Sendable (INSendPaymentIntentResponse) -> Void
    ) {
        completion(INSendPaymentIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSendPaymentIntent) async -> INSendPaymentIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    @available(*, deprecated)
    public func resolvePayee(
        for intent: INSendPaymentIntent, with completion: @escaping @Sendable (INPersonResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePayee(
        for intent: INSendPaymentIntent,
        with completion: @escaping @Sendable (INSendPaymentPayeeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePayee(for intent: INSendPaymentIntent) async -> INSendPaymentPayeeResolutionResult {
        await awaitCompletion { resolvePayee(for: intent, with: $0) }
    }

    @available(*, deprecated)
    public func resolveCurrencyAmount(
        for intent: INSendPaymentIntent, with completion: @escaping @Sendable (INCurrencyAmountResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveCurrencyAmount(
        for intent: INSendPaymentIntent,
        with completion: @escaping @Sendable (INSendPaymentCurrencyAmountResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveCurrencyAmount(
        for intent: INSendPaymentIntent
    ) async -> INSendPaymentCurrencyAmountResolutionResult
    {
        await awaitCompletion { resolveCurrencyAmount(for: intent, with: $0) }
    }

    public func resolveNote(
        for intent: INSendPaymentIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveNote(for intent: INSendPaymentIntent) async -> INStringResolutionResult {
        await awaitCompletion { resolveNote(for: intent, with: $0) }
    }
}

/// The reply to `INSendPaymentIntent`, with its result code.
open class INSendPaymentIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INSendPaymentIntentResponseCode = .unspecified
    open var paymentRecord: INPaymentRecord?

    override init() {
        super.init()
    }

    public init(code: INSendPaymentIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSendPaymentIntentResponse`.
public enum INSendPaymentIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureCredentialsUnverified = 6
    case failurePaymentsAmountBelowMinimum = 7
    case failurePaymentsAmountAboveMaximum = 8
    case failurePaymentsCurrencyUnsupported = 9
    case failureInsufficientFunds = 10
    case failureNoBankAccount = 11
    case failureNotEligible = 12
    case failureTermsAndConditionsAcceptanceRequired = 13
}

/// What a handler decided about a send payment payee parameter.
open class INSendPaymentPayeeResolutionResult: INPersonResolutionResult, @unchecked Sendable {
    public convenience init(personResolutionResult: INPersonResolutionResult) {
        self.init()
        outcome = personResolutionResult.outcome
        values = personResolutionResult.values
        reason = personResolutionResult.reason
    }

    open class func unsupported(forReason reason: INSendPaymentPayeeUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take a send payment payee value.
public enum INSendPaymentPayeeUnsupportedReason: Int, @unchecked Sendable {
    case credentialsUnverified = 1
    case insufficientFunds = 2
    case noAccount = 3
    case noValidHandle = 4
}

/// Asks the app to transfer money.
@available(*, deprecated)
open class INTransferMoneyIntent: INIntent, @unchecked Sendable {
    var _fromAccount: INPaymentAccount?
    open var fromAccount: INPaymentAccount? { _fromAccount }
    var _toAccount: INPaymentAccount?
    open var toAccount: INPaymentAccount? { _toAccount }
    var _transactionAmount: INPaymentAmount?
    open var transactionAmount: INPaymentAmount? { _transactionAmount }
    var _transactionScheduledDate: INDateComponentsRange?
    open var transactionScheduledDate: INDateComponentsRange? { _transactionScheduledDate }
    var _transactionNote: String?
    open var transactionNote: String? { _transactionNote }

    public override init() {
        super.init()
    }

    public init(
        from fromAccount: INPaymentAccount?, to toAccount: INPaymentAccount?, transactionAmount: INPaymentAmount?,
        transactionScheduledDate: INDateComponentsRange?, transactionNote: String?
    ) {
        super.init()
        self._fromAccount = fromAccount
        self._toAccount = toAccount
        self._transactionAmount = transactionAmount
        self._transactionScheduledDate = transactionScheduledDate
        self._transactionNote = transactionNote
    }
}

/// Handles `INTransferMoneyIntent`.
@available(*, deprecated)
public protocol INTransferMoneyIntentHandling: NSObjectProtocol {
    func handle(intent: INTransferMoneyIntent, completion: @escaping @Sendable (INTransferMoneyIntentResponse) -> Void)
    func handle(intent: INTransferMoneyIntent) async -> INTransferMoneyIntentResponse
    func confirm(intent: INTransferMoneyIntent, completion: @escaping @Sendable (INTransferMoneyIntentResponse) -> Void)
    func confirm(intent: INTransferMoneyIntent) async -> INTransferMoneyIntentResponse
    func resolveFromAccount(
        for intent: INTransferMoneyIntent,
        with completion: @escaping @Sendable (INPaymentAccountResolutionResult) -> Void
    )
    func resolveFromAccount(for intent: INTransferMoneyIntent) async -> INPaymentAccountResolutionResult
    func resolveToAccount(
        for intent: INTransferMoneyIntent,
        with completion: @escaping @Sendable (INPaymentAccountResolutionResult) -> Void
    )
    func resolveToAccount(for intent: INTransferMoneyIntent) async -> INPaymentAccountResolutionResult
    func resolveTransactionAmount(
        for intent: INTransferMoneyIntent,
        with completion: @escaping @Sendable (INPaymentAmountResolutionResult) -> Void
    )
    func resolveTransactionAmount(for intent: INTransferMoneyIntent) async -> INPaymentAmountResolutionResult
    func resolveTransactionScheduledDate(
        for intent: INTransferMoneyIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    )
    func resolveTransactionScheduledDate(
        for intent: INTransferMoneyIntent
    ) async -> INDateComponentsRangeResolutionResult
    func resolveTransactionNote(
        for intent: INTransferMoneyIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    )
    func resolveTransactionNote(for intent: INTransferMoneyIntent) async -> INStringResolutionResult
}

@available(*, deprecated)
extension INTransferMoneyIntentHandling {
    public func handle(intent: INTransferMoneyIntent) async -> INTransferMoneyIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INTransferMoneyIntent, completion: @escaping @Sendable (INTransferMoneyIntentResponse) -> Void
    ) {
        completion(INTransferMoneyIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INTransferMoneyIntent) async -> INTransferMoneyIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveFromAccount(
        for intent: INTransferMoneyIntent,
        with completion: @escaping @Sendable (INPaymentAccountResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveFromAccount(for intent: INTransferMoneyIntent) async -> INPaymentAccountResolutionResult {
        await awaitCompletion { resolveFromAccount(for: intent, with: $0) }
    }

    public func resolveToAccount(
        for intent: INTransferMoneyIntent,
        with completion: @escaping @Sendable (INPaymentAccountResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveToAccount(for intent: INTransferMoneyIntent) async -> INPaymentAccountResolutionResult {
        await awaitCompletion { resolveToAccount(for: intent, with: $0) }
    }

    public func resolveTransactionAmount(
        for intent: INTransferMoneyIntent,
        with completion: @escaping @Sendable (INPaymentAmountResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTransactionAmount(for intent: INTransferMoneyIntent) async -> INPaymentAmountResolutionResult {
        await awaitCompletion { resolveTransactionAmount(for: intent, with: $0) }
    }

    public func resolveTransactionScheduledDate(
        for intent: INTransferMoneyIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTransactionScheduledDate(
        for intent: INTransferMoneyIntent
    ) async -> INDateComponentsRangeResolutionResult
    {
        await awaitCompletion { resolveTransactionScheduledDate(for: intent, with: $0) }
    }

    public func resolveTransactionNote(
        for intent: INTransferMoneyIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTransactionNote(for intent: INTransferMoneyIntent) async -> INStringResolutionResult {
        await awaitCompletion { resolveTransactionNote(for: intent, with: $0) }
    }
}

/// The reply to `INTransferMoneyIntent`, with its result code.
@available(*, deprecated)
open class INTransferMoneyIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INTransferMoneyIntentResponseCode = .unspecified
    open var code: INTransferMoneyIntentResponseCode { _code }
    var _fromAccount: INPaymentAccount?
    open var fromAccount: INPaymentAccount? {
        get { _fromAccount }
        set { _fromAccount = newValue }
    }
    var _toAccount: INPaymentAccount?
    open var toAccount: INPaymentAccount? {
        get { _toAccount }
        set { _toAccount = newValue }
    }
    var _transactionAmount: INPaymentAmount?
    open var transactionAmount: INPaymentAmount? {
        get { _transactionAmount }
        set { _transactionAmount = newValue }
    }
    var _transactionScheduledDate: INDateComponentsRange?
    open var transactionScheduledDate: INDateComponentsRange? {
        get { _transactionScheduledDate }
        set { _transactionScheduledDate = newValue }
    }
    var _transactionNote: String?
    open var transactionNote: String? {
        get { _transactionNote }
        set { _transactionNote = newValue }
    }
    var _transferFee: INCurrencyAmount?
    open var transferFee: INCurrencyAmount? {
        get { _transferFee }
        set { _transferFee = newValue }
    }

    override init() {
        super.init()
    }

    public init(code: INTransferMoneyIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INTransferMoneyIntentResponse`.
@available(*, deprecated)
public enum INTransferMoneyIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureCredentialsUnverified = 6
    case failureInsufficientFunds = 7
}
