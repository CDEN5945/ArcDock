import AppKit
import SwiftUI
import UniformTypeIdentifiers
import Vision

private enum OCRLanguage: String, CaseIterable, Identifiable {
    case korean = "ko-KR"
    case english = "en-US"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .korean: L10n.tr("Korean")
        case .english: L10n.tr("English")
        }
    }
}

struct Image2TextView: View {
    let context: ToolContext

    @AppStorage(LanguageSettings.key) private var language = LanguageSettings.current.rawValue
    @State private var image: NSImage?
    @State private var sourceCGImage: CGImage?
    @State private var selectedOCRLanguage: OCRLanguage = .korean
    @State private var extractedText = ""
    @State private var isImporterPresented = false
    @State private var isRecognizing = false
    @State private var errorMessage: String?

    var body: some View {
        let _ = language
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(L10n.tr("Image2Text"), systemImage: "text.viewfinder")
                    .font(.headline)
                Spacer()
                Button(L10n.tr("Close"), systemImage: "xmark", action: context.close)
                    .labelStyle(.iconOnly)
            }

            HStack(spacing: 16) {
                VStack(spacing: 12) {
                    if let image {
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ContentUnavailableView(L10n.tr("Choose an image"), systemImage: "photo", description: Text(L10n.tr("Select an image to extract its text.")))
                    }
                    Button(L10n.tr("Choose Image"), systemImage: "photo.badge.plus") {
                        isImporterPresented = true
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(12)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(L10n.tr("Extracted Text"))
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Picker(L10n.tr("OCR Language"), selection: $selectedOCRLanguage) {
                            ForEach(OCRLanguage.allCases) { language in
                                Text(language.title).tag(language)
                            }
                        }
                        .labelsHidden()
                        .help(L10n.tr("OCR Language"))
                    }
                    if isRecognizing {
                        ProgressView(L10n.tr("Recognizing text…"))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            Text(extractedText)
                                .font(.body)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                                .padding(6)
                        }
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
                    }
                    if let errorMessage {
                        Text(errorMessage).font(.caption).foregroundStyle(.red)
                    }
                    Text(L10n.tr("Select text above to copy it."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .onChange(of: selectedOCRLanguage) { _, _ in
            if let sourceCGImage { recognizeText(in: sourceCGImage) }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
        .fileImporter(isPresented: $isImporterPresented, allowedContentTypes: [.image]) { result in
            guard case let .success(url) = result else { return }
            let hasAccess = url.startAccessingSecurityScopedResource()
            defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
            guard let loadedImage = NSImage(contentsOf: url),
                  let cgImage = loadedImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                errorMessage = L10n.tr("Could not read this image.")
                return
            }
            image = loadedImage
            sourceCGImage = cgImage
            recognizeText(in: cgImage)
        }
    }

    private func recognizeText(in image: CGImage) {
        isRecognizing = true
        errorMessage = nil
        extractedText = ""
        let recognitionLanguage = selectedOCRLanguage.rawValue
        Task.detached(priority: .userInitiated) {
            do {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.recognitionLanguages = [recognitionLanguage]
                request.usesLanguageCorrection = true
                try VNImageRequestHandler(cgImage: image).perform([request])
                let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
                await MainActor.run {
                    extractedText = text
                    isRecognizing = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isRecognizing = false
                }
            }
        }
    }
}
