import LeashCore
import SwiftUI
import UniformTypeIdentifiers

/// Export a fresh reading of the range that was visible when the user chose Export.
struct HistoryExport: View {
    let control: FilterControl
    let request: HistoryRequest
    @State private var document: Document?
    @State private var preparing = false
    @State private var exporting = false
    @State private var failure: String?

    private struct Document: FileDocument {
        static let readableContentTypes: [UTType] = [.commaSeparatedText]
        let data: Data

        init(_ history: HourlyHistory) {
            data = Data(history.csv.utf8)
        }

        init(configuration: ReadConfiguration) throws {
            guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
            self.data = data
        }

        func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
            FileWrapper(regularFileWithContents: data)
        }
    }

    var body: some View {
        Button("Export History…", systemImage: "square.and.arrow.up") {
            preparing = true
            let selected = request
            Task {
                defer { preparing = false }
                guard case .success(let history) = await control.history(selected) else {
                    failure = "Leash couldn't read the saved hours. Try again."
                    return
                }
                let now = Date()
                let csv = await Task.detached(priority: .userInitiated) {
                    Document(HourlyHistory(request: selected, history: history, now: now, calendar: .leash))
                }.value
                document = csv
                exporting = true
            }
        }
        .help("Export saved hourly downloads and uploads as CSV. Carrier corrections are excluded.")
        .disabled(preparing || exporting || control.reachable != true || control.snapshot?.answersHistory != true)
        .fileExporter(
            isPresented: $exporting, document: document, contentType: .commaSeparatedText,
            defaultFilename: "Leash History"
        ) { result in
            if case .failure(let error) = result { failure = error.localizedDescription }
            document = nil
        }
        .alert(
            "Couldn't export history", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button("OK") { failure = nil }
        } message: {
            Text(failure ?? "")
        }
    }
}
