import Foundation
import PDFKit
import UniformTypeIdentifiers

enum ReceiptParser {
    struct ParsedItem: Identifiable {
        let id = UUID()
        var name: String
        var quantity: Double
        var unit: String
        var category: FoodCategory
        var keep: Bool = true
    }

    enum ReceiptError: LocalizedError {
        case unreadable
        case empty
        case decode(String)

        var errorDescription: String? {
            switch self {
            case .unreadable: return "Could not read this file. Try a PDF or plain text receipt for now."
            case .empty: return "This receipt looks empty."
            case .decode(let s): return "Grok returned something I could not parse:\n\(s.prefix(400))"
            }
        }
    }

    static func extractText(from url: URL) throws -> String {
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }

        let ext = url.pathExtension.lowercased()
        if ext == "pdf" {
            guard let pdf = PDFDocument(url: url), let s = pdf.string, !s.isEmpty else {
                throw ReceiptError.unreadable
            }
            return s
        }
        if ext == "txt" || ext == "csv" {
            return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        }
        // Image OCR can come in Phase 2 via Vision; for now ask user for PDF/text.
        throw ReceiptError.unreadable
    }

    static func parse(text: String) async throws -> [ParsedItem] {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ReceiptError.empty
        }

        let categories = FoodCategory.allCases.map(\.rawValue).joined(separator: "|")
        let system = """
        You parse grocery receipts into structured items.
        Return ONLY a JSON array. No prose, no markdown fences.
        Each item is an object with keys:
          "name"      string, lowercase, short (e.g. "whole milk", "chicken thighs")
          "quantity"  number (default 1)
          "unit"      string, one of: ea, lb, oz, gal, qt, pt, ct, pkg
          "category"  one of: \(categories)
        Skip non-grocery lines: subtotals, totals, tax, fees, tip, store info, dates, payment lines.
        Combine duplicate items if obvious.
        """
        let user = "Receipt text:\n\n\(text)"

        let raw = try await LLMClient.shared.complete(system: system, user: user, temperature: 0.1)
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let data = cleaned.data(using: .utf8) else {
            throw ReceiptError.decode(cleaned)
        }

        struct Raw: Decodable {
            var name: String
            var quantity: Double?
            var unit: String?
            var category: String?
        }
        do {
            let raws = try JSONDecoder().decode([Raw].self, from: data)
            return raws.map {
                ParsedItem(
                    name: $0.name,
                    quantity: $0.quantity ?? 1,
                    unit: $0.unit ?? "ea",
                    category: FoodCategory.from($0.category ?? "other")
                )
            }
        } catch {
            throw ReceiptError.decode(cleaned)
        }
    }
}
