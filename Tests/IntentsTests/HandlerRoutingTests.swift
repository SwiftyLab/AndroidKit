import Foundation
import Intents
import Testing

/// Extensions can implement just the callback. Verify that the async entry point dispatches to that
/// implementation with the original request.
private class Reply<Request: INIntent, Response: INIntentResponse>: NSObject {
    let request: Request
    let response: Response

    init(_ request: Request, _ response: Response) {
        self.request = request
        self.response = response
    }

    func handle(intent: Request, completion: @escaping @Sendable (Response) -> Void) {
        #expect(intent === request)
        completion(response)
    }
}

@Suite struct HandlerRoutingTests {
    @Test func asyncHandleCallsTheCompletionHandlerImplementation() async {
        final class Handler: Reply<INAnswerCallIntent, INAnswerCallIntentResponse>, INAnswerCallIntentHandling {}
        let request = INAnswerCallIntent()
        let response = INAnswerCallIntentResponse(code: .success, userActivity: nil)
        let handler: any INAnswerCallIntentHandling = Handler(request, response)
        #expect(await handler.handle(intent: request) === response)
    }

    @Test func asyncHandleUsesTheIntentSpecificSelector() async {
        final class Handler: Reply<INCancelRideIntent, INCancelRideIntentResponse>, INCancelRideIntentHandling {
            func handle(cancelRide intent: INCancelRideIntent, completion: @escaping @Sendable (INCancelRideIntentResponse) -> Void) {
                handle(intent: intent, completion: completion)
            }
        }
        let request = INCancelRideIntent(rideIdentifier: "ride-7")
        let response = INCancelRideIntentResponse(code: .success, userActivity: nil)
        let handler: any INCancelRideIntentHandling = Handler(request, response)
        #expect(await handler.handle(cancelRide: request) === response)
    }
}
