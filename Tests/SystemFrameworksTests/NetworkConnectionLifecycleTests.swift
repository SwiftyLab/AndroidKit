import Dispatch
import Foundation
@testable import Network
import Testing

@Suite struct NetworkConnectionLifecycleTests {
    @Test func receiveSubmittedAfterTheDrainBeforeTheStateChangeCompletesOnce() {
        let connection = NWConnection(host: "127.0.0.1", port: 8042, using: .tcp)
        let queue = ReceiveQueue()
        let replies = Inbox<NWError?>()
        // Reproduce the interval between receiver.cancel and transition(to: .cancelled)
        // without depending on a particular ordering of the writer and calling threads.
        queue.cancel(connection)
        queue.add(.init(minimum: 1, maximum: 1, wholeMessage: false) { _, _, _, error in
            replies.put(error)
        }, connection: connection)
        #expect(replies.wait() == .some(.posix(.ECANCELED)))
        queue.cancel(connection)
        #expect(replies.all == [.cancelled])
    }

    @Test func cancellationBeforeStartingCompletesBothPendingAndSubsequentWork() {
        let connection = NWConnection(host: "127.0.0.1", port: 8042, using: .tcp)
        let pending = Inbox<NWError>()
        let subsequent = Inbox<NWError>()
        let sends = Inbox<NWError>()
        connection.receiveMessage { _, _, _, error in
            if let error { pending.put(error) }
        }
        connection.forceCancel()
        #expect(connection.state == .cancelled)
        connection.receiveMessage { _, _, _, error in
            if let error { subsequent.put(error) }
        }
        let empty = NWConnection.ContentContext(identifier: "preflight", metadata: nil)
        connection.send(content: Data([1]), contentContext: empty, completion: .contentProcessed { error in
            if let error { sends.put(error) }
        })
        #expect(pending.wait() == .cancelled)
        #expect(subsequent.wait() == .cancelled)
        #expect(sends.wait() == .cancelled)
        #expect(empty.protocolMetadata.isEmpty)
    }

    @Test func collectingAfterConnectionReleaseReportsNoPhantomTraffic() throws {
        func detachedReport() -> NWConnection.PendingDataTransferReport {
            let connection = NWConnection(host: "127.0.0.1", port: 8042, using: .tcp)
            return connection.startDataTransferReport()
        }
        let reports = Inbox<NWConnection.DataTransferReport>()
        detachedReport().collect(queue: DispatchQueue(label: "released-connection")) { reports.put($0) }
        let report = try #require(reports.wait())
        let total = report.aggregatePathReport
        #expect(total.interface.type == .other)
        #expect(total.receivedIPPacketCount == 0 && total.sentIPPacketCount == 0)
        #expect(total.sentApplicationByteCount == 0 && total.receivedApplicationByteCount == 0)
        #expect(total.sentTransportByteCount == 0 && total.receivedTransportByteCount == 0)
    }
}
