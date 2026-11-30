import SwiftUI

@main
struct GetMeRateApp: App {
    var body: some Scene {
        WindowGroup {
            RatesView()
        }
    }
}

private struct Rate: Decodable, Identifiable {
    let currencyPair: String
    let rate: Double
    let provider: String
    let providerTimestamp: String

    var id: String { currencyPair }
    var quoteCurrency: String { String(currencyPair.split(separator: "/").last ?? "") }
    var baseCurrency: String { String(currencyPair.split(separator: "/").first ?? "") }
}

private struct RatesView: View {
    @State private var rates: [Rate] = []
    @State private var pair = "NZD/INR"
    @State private var amount = "100"
    @State private var errorMessage: String?

    private var selected: Rate? { rates.first { $0.id == pair } }

    var body: some View {
        NavigationStack {
            List {
                if let selected {
                    Section("Convert currency") {
                        Picker("Currency pair", selection: $pair) {
                            ForEach(rates) { rate in
                                Text(rate.currencyPair).tag(rate.id)
                            }
                        }
                        LabeledContent("Amount in \(selected.baseCurrency)") {
                            TextField("Amount", text: $amount)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                        }
                        if let value = try? FloatingPointFormatStyle<Double>.number.parseStrategy.parse(amount),
                           value.isFinite,
                           value >= 0, (value * selected.rate).isFinite {
                            LabeledContent("Converted amount") {
                                Text((value * selected.rate).formatted(.currency(code: selected.quoteCurrency)))
                                    .fontWeight(.semibold)
                            }
                        }
                    }
                }
                if !rates.isEmpty {
                    Section("Reference rates") {
                        ForEach(rates) { rate in
                            VStack(alignment: .leading, spacing: 4) {
                                LabeledContent(rate.currencyPair, value: rate.rate.formatted())
                                Text(rate.provider)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if let date = try? Date(rate.providerTimestamp, strategy: .iso8601) {
                                    Text(date.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                if let errorMessage {
                    Section {
                        Text(errorMessage)
                        Button("Try again") { Task { await loadRates() } }
                    }
                } else if rates.isEmpty {
                    ProgressView("Loading rates")
                }
            }
            .navigationTitle("GetMeRate")
            .refreshable { await loadRates() }
            .task { await loadRates() }
        }
    }

    @MainActor
    private func loadRates() async {
        guard let url = URL(string: "https://getmerate.com/api/rates") else { return }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw URLError(.badServerResponse)
            }
            let available = try JSONDecoder().decode([Rate].self, from: data)
            guard let first = available.first else { throw URLError(.resourceUnavailable) }
            if !available.contains(where: { $0.id == pair }) { pair = first.id }
            rates = available
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            if !Task.isCancelled {
                errorMessage = "Couldn’t load exchange rates. Try again in a moment."
            }
        }
    }
}
