// ScannerView.swift — Main scanner tab: idle, barcode, OCR, results

import SwiftUI
import PhotosUI
import AVFoundation

struct ScannerView: View {
    let profileStore: ProfileStore
    let lang: AppLanguage
    let onOpenProfiles: () -> Void

    @State private var scanMode: ScanMode? = nil
    @State private var product: OFFProduct? = nil
    @State private var ocrText: String? = nil
    @State private var detectionResults: [DetectionResult]? = nil
    @State private var aiProvider: AIProvider = .none
    @State private var error: String? = nil
    @State private var errorDetail: String? = nil
    @State private var showNoIngredientsModal = false
    @State private var isLoading = false
    @State private var showImagePicker = false
    @State private var pickedImage: UIImage? = nil
    @State private var supplementingProduct: OFFProduct? = nil
    @State private var currentBarcode: String? = nil
    @State private var ocrCapturedImage: UIImage? = nil

    @Environment(ScanHistoryStore.self) private var scanHistory

    private var t: Labels { Labels(lang: lang) }

    enum ScanMode {
        case barcode, ocr
    }

    enum TagMatch {
        case allergy, intolerance, none
    }

    var body: some View {
        Group {
            if scanMode == .barcode {
                barcodeCameraView
            } else if isLoading {
                loadingView
            } else if let product {
                productResultView(product)
            } else if let error {
                errorView(error)
            } else {
                idleView
            }
        }
        .sheet(isPresented: $showNoIngredientsModal) {
            noIngredientsModalView
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $showImagePicker) {
            CameraAccessView(t: t, onCancel: { showImagePicker = false }) {
                PhotoCaptureView(
                    labels: t,
                    onPhotoCaptured: { image in
                        pickedImage = image
                        showImagePicker = false
                    },
                    onCancel: { showImagePicker = false }
                )
            }
        }
        .onChange(of: profileStore.profiles) {
            // A profile changed while a result is on screen: check the product again
            guard let product, !isLoading else { return }
            detectionResults = detect(product)
        }
        .onChange(of: pickedImage) { _, newImage in
            if let image = newImage {
                if supplementingProduct != nil {
                    Task { await processSupplementOCR(image) }
                } else {
                    Task { await processOCRImage(image) }
                }
            }
        }
    }

    // MARK: - Idle

    private var idleView: some View {
        VStack(spacing: 0) {
            // Scan buttons — always visible at top
            VStack(spacing: 12) {
                Image(systemName: "barcode.viewfinder")
                    .font(.system(size: 72))
                    .foregroundStyle(.secondary)

                Text(t.scanPrompt)
                    .foregroundStyle(.secondary)

                Button {
                    scanMode = .barcode
                } label: {
                    Label(t.scanBtn, systemImage: "barcode.viewfinder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button {
                    startOCR()
                } label: {
                    Label(t.ocrBtn, systemImage: "doc.text.viewfinder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 24)

            // Recent scans — scrollable list with swipe-to-delete
            if !scanHistory.recentScans.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(t.recentTitle)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                        .padding(.horizontal, 24)

                    List {
                        ForEach(scanHistory.recentScans) { scan in
                            Button {
                                openRecentScan(scan)
                            } label: {
                                recentScanRow(scan)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    scanHistory.removeScan(id: scan.id)
                                } label: {
                                    Label(t.deleteProfile, systemImage: "trash")
                                }
                            }
                            .listRowInsets(EdgeInsets())
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            } else {
                Spacer()
            }
        }
        .background(Color(.systemGroupedBackground))
    }

    private func recentScanRow(_ scan: ScanResult) -> some View {
        let status = verdict(for: scan.productData)
        return HStack(spacing: 12) {
            Image(systemName: scan.source == .ocr ? "doc.text" : "cube")
                .foregroundStyle(.blue)
                .frame(width: 36, height: 36)
                .background(Color.blue.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                Text(scan.productName.isEmpty ? t.unknownProduct : scan.productName)
                    .lineLimit(1)
                    .font(.subheadline)
                    .fontWeight(.medium)

                HStack(spacing: 6) {
                    Text(t.formatDate(scan.scannedAt))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if scan.source == .ocr {
                        Text(t.ocrSourceLabel)
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.blue.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .foregroundStyle(.blue)
                    }
                }
            }

            Spacer()

            Image(systemName: status.icon)
                .foregroundStyle(status.color)
                .accessibilityLabel(status.title(t))

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    // MARK: - Barcode camera

    private var barcodeCameraView: some View {
        CameraAccessView(t: t, onCancel: { scanMode = nil }) {
            BarcodeScannerView(
                labels: t,
                onBarcodeScanned: { barcode in
                    scanMode = nil
                    Task { await fetchProduct(barcode: barcode) }
                },
                onCancel: { scanMode = nil }
            )
        }
    }

    // MARK: - Loading

    private var loadingView: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.large)
            Text(scanMode == .ocr ? t.ocrLoading : t.loading)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }

    // MARK: - Error

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 48))
                .foregroundStyle(.orange)
                .accessibilityHidden(true)

            Text(message)
                .font(.title2.bold())
                .multilineTextAlignment(.center)

            if let errorDetail {
                Text(errorDetail)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Button {
                startOCR()
            } label: {
                Label(t.ocrBtn, systemImage: "doc.text.viewfinder")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Button {
                scanMode = .barcode
                error = nil
                errorDetail = nil
            } label: {
                Label(t.scanAgain, systemImage: "barcode.viewfinder")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)

            Button(t.backHome) {
                resetState()
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }

    // MARK: - No ingredients modal

    private var noIngredientsModalView: some View {
        VStack(spacing: 24) {
            // Close button
            HStack {
                Spacer()
                Button {
                    showNoIngredientsModal = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 36, height: 36)
                        .background(Color(.systemGray5))
                        .clipShape(Circle())
                }
                .accessibilityLabel(t.close)
            }
            .padding(.top, 8)

            Spacer()

            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 56))
                .foregroundStyle(.orange)

            Text(t.noIngredientsTitle)
                .font(.title.bold())
                .multilineTextAlignment(.center)

            Text(t.noIngredientsSuggest)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)

            Spacer()

            Button {
                showNoIngredientsModal = false
                supplementWithOCR()
            } label: {
                Label(t.ocrBtn, systemImage: "barcode.viewfinder")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

        }
        .padding(24)
    }

    // MARK: - Product result

    private func productResultView(_ product: OFFProduct) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // The answer first, in large type
                verdictView(product)

                Text(product.displayName.isEmpty ? t.unknownProduct : product.displayName)
                    .font(.title3)
                    .fontWeight(.semibold)

                // A failed label photo keeps the product on screen, so show the reason here
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                }

                // Ingredients
                VStack(alignment: .leading, spacing: 6) {
                    Text(t.ingredients)
                        .font(.subheadline)
                        .fontWeight(.semibold)

                    if let text = product.ingredientsText, !text.isEmpty {
                        Text(highlightedIngredients(text))
                            .font(.subheadline)
                    } else {
                        Text(t.unavailable)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .italic()
                    }
                }

                // Declared allergens (barcode mode)
                let tags = product.allergensTags ?? []
                if !tags.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t.declaredAllergens)
                            .font(.subheadline)
                            .fontWeight(.semibold)

                        FlowLayout(spacing: 6) {
                            ForEach(tags, id: \.self) { tag in
                                let cleaned = tag.replacingOccurrences(
                                    of: #"^[a-z]{2}:"#, with: "", options: .regularExpression)
                                let match = tagMatchType(tag)
                                HStack(spacing: 3) {
                                    if match == .allergy {
                                        Text("⛔️").font(.caption2)
                                    } else if match == .intolerance {
                                        Text("⚠️").font(.caption2)
                                    }
                                    Text(cleaned)
                                        .font(.caption)
                                        .fontWeight(match != .none ? .semibold : .regular)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 3)
                                .background(
                                    match == .allergy ? Color.red.opacity(0.2) :
                                    match == .intolerance ? Color.orange.opacity(0.2) :
                                    Color.yellow.opacity(0.2)
                                )
                                .clipShape(Capsule())
                            }
                        }
                    }
                }

                // OCR extracted text (collapsible)
                if let ocrText {
                    OCRTextSection(ocrText: ocrText, t: t)
                }

                // OCR photo proof (collapsible)
                if let ocrImage = ocrCapturedImage {
                    OCRPhotoSection(image: ocrImage, t: t)
                }

                // Action buttons
                HStack(spacing: 10) {
                    Button {
                        resetState()
                    } label: {
                        Label(t.backHome, systemImage: "arrow.left")
                    }
                    .buttonStyle(.bordered)

                    Button {
                        resetState()
                        scanMode = .barcode
                    } label: {
                        Label(t.scanAgain, systemImage: "barcode.viewfinder")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.top, 8)
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
    }

    // MARK: - Verdict

    private func detect(_ product: OFFProduct) -> [DetectionResult] {
        detectAllProfiles(
            profileStore.activeProfiles,
            ingredientsText: product.ingredientsText,
            allergenTags: product.allergensTags,
            tracesTags: product.tracesTags)
    }

    private func verdict(for product: OFFProduct?, results: [DetectionResult]? = nil) -> Verdict {
        guard let product else { return .noIngredients }
        return Verdict(results: results ?? detect(product),
                       hasProfiles: !profileStore.activeProfiles.isEmpty,
                       hasIngredients: hasIngredients(product.ingredientsText))
    }

    private func verdictView(_ product: OFFProduct) -> some View {
        let results = detectionResults ?? detect(product)
        return VerdictView(
            verdict: verdict(for: product, results: results),
            results: results,
            profiles: profileStore.activeProfiles,
            ingredientsText: product.ingredientsText ?? "",
            t: t,
            onOpenProfiles: onOpenProfiles,
            onPhotograph: supplementWithOCR)
    }

    // MARK: - Unified detection (keywords + AI additive)

    /// Run allergen detection: keywords always run first (reliable synonym matching),
    /// then AI adds extra findings when available.
    /// Keywords handle synonym groups (e.g. "blé" → gluten) + compound neutralization.
    /// AI adds context-aware findings that keywords might miss.
    private func runDetection(
        ingredientsText: String?,
        allergenTags: [String]?,
        tracesTags: [String]? = nil,
        barcode: String? = nil
    ) async -> [DetectionResult] {
        let profiles = profileStore.activeProfiles
        guard !profiles.isEmpty else { return [] }

        // Always run keyword detection first (reliable synonym matching + compound neutralization)
        let keywordResults = detectAllProfiles(
            profiles, ingredientsText: ingredientsText, allergenTags: allergenTags, tracesTags: tracesTags)

        let provider = await OnDeviceAIService.getProvider()
        aiProvider = provider
        // "May contain" statements are handled by the keywords only
        let text = splitTraces(ingredientsText ?? "").ingredients

        if provider == .apple && !text.isEmpty {
            // AI adds context-aware findings on top of keyword results
            let aiDetected = await OnDeviceAIService.analyzeWithAppleIntelligence(
                ingredientsText: text, profiles: profiles, barcode: barcode)

            if aiDetected.isEmpty {
                return keywordResults
            }
            return mergeWithAIFindings(
                keywordResults: keywordResults, aiDetected: aiDetected,
                profiles: profiles, ingredientsText: text)
        } else {
            return keywordResults
        }
    }

    // MARK: - Actions

    private func fetchProduct(barcode: String) async {
        isLoading = true
        error = nil
        errorDetail = nil
        product = nil
        ocrText = nil
        detectionResults = nil
        currentBarcode = barcode

        do {
            let fetched = try await OpenFoodFactsService.fetchProduct(barcode: barcode)
            product = fetched
            scanHistory.addScan(barcode: barcode, product: fetched, source: .barcode)

            // Run detection (AI if available, keyword fallback)
            detectionResults = await runDetection(
                ingredientsText: fetched.ingredientsText,
                allergenTags: fetched.allergensTags,
                tracesTags: fetched.tracesTags,
                barcode: barcode)

            // Show modal if no ingredients available and no allergens detected
            if !hasIngredients(fetched.ingredientsText) && !profileStore.activeProfiles.isEmpty && (detectionResults ?? []).isEmpty {
                showNoIngredientsModal = true
            }
        } catch let offError as OpenFoodFactsError {
            switch offError {
            case .notFound:
                self.error = t.notFoundTitle
                errorDetail = t.notFoundSubtitle
            default:
                self.error = t.networkErrorTitle
                errorDetail = t.networkErrorSubtitle
            }
        } catch {
            self.error = t.networkErrorTitle
            errorDetail = t.networkErrorSubtitle
        }

        isLoading = false
    }

    private func startOCR() {
        showImagePicker = true
    }

    private func processOCRImage(_ image: UIImage) async {
        isLoading = true
        scanMode = .ocr
        error = nil
        errorDetail = nil
        product = nil
        ocrText = nil
        detectionResults = nil
        ocrCapturedImage = image

        do {
            // Step 1: OCR — extract raw text
            let rawText = try await OCRService.recognizeText(from: image)
            ocrText = rawText

            // Step 2: Extract only ingredients via AI (if available), keyword fallback otherwise
            var ingredientsText = rawText
            let provider = await OnDeviceAIService.getProvider()
            if provider == .apple {
                if let extracted = await OnDeviceAIService.extractIngredientsFromOCR(fullText: rawText) {
                    ingredientsText = extracted
                }
            } else {
                if let extracted = OnDeviceAIService.extractIngredientsKeyword(fullText: rawText) {
                    ingredientsText = extracted
                }
            }
            ingredientsText = addingTraceStatements(to: ingredientsText, from: rawText)

            // Step 3: Run detection (keywords first, AI additive)
            detectionResults = await runDetection(ingredientsText: ingredientsText, allergenTags: nil)

            let ocrProduct = OFFProduct(
                productName: t.ocrProductName,
                productNameFr: lang == .fr ? t.ocrProductName : nil,
                ingredientsText: ingredientsText,
                allergensTags: []
            )
            product = ocrProduct
            scanHistory.addScan(barcode: "ocr-\(Date().timeIntervalSince1970)", product: ocrProduct, source: .ocr)

        } catch OCRService.OCRError.noTextFound {
            self.error = t.ocrErrorEmpty
        } catch {
            self.error = t.ocrErrorFailed
        }

        isLoading = false
        scanMode = nil
        pickedImage = nil
    }

    private func openRecentScan(_ scan: ScanResult) {
        product = scan.productData
        ocrText = nil
        error = nil
        // Keyword results immediately (reliable), then AI adds on top
        if let pd = scan.productData {
            detectionResults = detect(pd)

            if !hasIngredients(pd.ingredientsText) && !profileStore.activeProfiles.isEmpty && (detectionResults ?? []).isEmpty {
                showNoIngredientsModal = true
            }
        } else {
            detectionResults = nil
        }
    }

    private func resetState() {
        scanMode = nil
        product = nil
        ocrText = nil
        detectionResults = nil
        error = nil
        errorDetail = nil
        isLoading = false
        pickedImage = nil
        supplementingProduct = nil
        currentBarcode = nil
        ocrCapturedImage = nil
        showNoIngredientsModal = false
    }

    private func supplementWithOCR() {
        supplementingProduct = product
        showImagePicker = true
    }

    private func processSupplementOCR(_ image: UIImage) async {
        guard let original = supplementingProduct else { return }
        isLoading = true
        error = nil
        ocrCapturedImage = image

        do {
            let rawText = try await OCRService.recognizeText(from: image)
            ocrText = rawText

            // Extract only ingredients via AI (if available), keyword fallback otherwise
            var ingredientsText = rawText
            let provider = await OnDeviceAIService.getProvider()
            if provider == .apple {
                if let extracted = await OnDeviceAIService.extractIngredientsFromOCR(fullText: rawText) {
                    ingredientsText = extracted
                }
            } else {
                if let extracted = OnDeviceAIService.extractIngredientsKeyword(fullText: rawText) {
                    ingredientsText = extracted
                }
            }
            ingredientsText = addingTraceStatements(to: ingredientsText, from: rawText)

            // Merge OCR ingredients into the original barcode product
            let merged = OFFProduct(
                productName: original.productName,
                productNameFr: original.productNameFr,
                ingredientsText: ingredientsText,
                allergensTags: original.allergensTags,
                tracesTags: original.tracesTags
            )
            product = merged

            // Run detection (AI primary, keyword fallback)
            detectionResults = await runDetection(
                ingredientsText: ingredientsText, allergenTags: merged.allergensTags, tracesTags: merged.tracesTags)

            // Update scan history with merged product
            if let barcode = currentBarcode {
                scanHistory.addScan(barcode: barcode, product: merged, source: .barcode)
            }

        } catch OCRService.OCRError.noTextFound {
            self.error = t.ocrErrorEmpty
        } catch {
            self.error = t.ocrErrorFailed
        }

        isLoading = false
        supplementingProduct = nil
        pickedImage = nil
    }

    // MARK: - Helpers

    private func tagMatchType(_ tag: String) -> TagMatch {
        for profile in profileStore.activeProfiles {
            if profile.allergies.contains(where: { tagMatches(tag, entry: $0, profile: profile) }) {
                return .allergy
            }
            if profile.intolerances.contains(where: { tagMatches(tag, entry: $0, profile: profile) }) {
                return .intolerance
            }
        }
        return .none
    }

    private func highlightedIngredients(_ text: String) -> AttributedString {
        guard let results = detectionResults, !results.isEmpty else {
            return AttributedString(text)
        }

        struct HighlightRange {
            let range: Range<String.Index>
            let color: Color
        }
        var highlights: [HighlightRange] = []

        func add(_ ranges: [Range<String.Index>], color: Color) {
            // Longer names first, to avoid partial highlights
            for range in ranges.sorted(by: { text[$0].count > text[$1].count })
            where !highlights.contains(where: { $0.range.overlaps(range) }) {
                highlights.append(HighlightRange(range: range, color: color))
            }
        }

        var contained: [Range<String.Index>] = []
        var traces: [Range<String.Index>] = []
        for result in results {
            guard let profile = profileStore.activeProfiles.first(where: { $0.id == result.profileId }) else { continue }
            for entry in result.contained {
                let found = evidence(for: entry, profile: profile, in: text)
                contained += found.contained
                if profile.alertTraces { traces += found.traces }
            }
            for entry in result.traces { traces += evidence(for: entry, profile: profile, in: text).traces }
        }
        add(contained, color: Verdict.containsColor)
        add(traces, color: Verdict.checkColor)

        highlights.sort { $0.range.lowerBound < $1.range.lowerBound }

        // Build attributed string with highlights
        var attributed = AttributedString()
        var current = text.startIndex

        for h in highlights {
            if current < h.range.lowerBound {
                attributed.append(AttributedString(text[current..<h.range.lowerBound]))
            }
            var segment = AttributedString(text[h.range])
            segment.foregroundColor = .white
            segment.backgroundColor = h.color
            segment.font = .subheadline.bold()
            attributed.append(segment)
            current = h.range.upperBound
        }

        if current < text.endIndex {
            attributed.append(AttributedString(text[current..<text.endIndex]))
        }

        return attributed
    }
}

// MARK: - OCR Text Section (collapsible)

struct OCRTextSection: View {
    let ocrText: String
    let t: Labels
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation { expanded.toggle() }
            } label: {
                HStack {
                    Text(t.ocrExtractedText)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color(.label))
                    Spacer()
                    Text(expanded ? t.ocrTextHide : t.ocrTextShow)
                        .font(.subheadline)
                        .foregroundStyle(.blue)
                }
            }

            if expanded {
                Text(ocrText)
                    .font(.caption)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }
}

// MARK: - OCR Photo Section (collapsible)

struct OCRPhotoSection: View {
    let image: UIImage
    let t: Labels
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation { expanded.toggle() }
            } label: {
                HStack {
                    Text(t.ocrPhotoTitle)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color(.label))
                    Spacer()
                    Text(expanded ? t.ocrTextHide : t.ocrTextShow)
                        .font(.subheadline)
                        .foregroundStyle(.blue)
                }
            }

            if expanded {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }
}

// MARK: - Photo Capture (custom AVCaptureSession camera — rear only, full screen)

struct PhotoCaptureView: UIViewControllerRepresentable {
    let labels: Labels
    let onPhotoCaptured: (UIImage) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> PhotoCaptureViewController {
        let vc = PhotoCaptureViewController()
        vc.onPhotoCaptured = onPhotoCaptured
        vc.onCancel = onCancel
        vc.labels = labels
        return vc
    }

    func updateUIViewController(_ uiViewController: PhotoCaptureViewController, context: Context) {}
}

class PhotoCaptureViewController: UIViewController {
    var onPhotoCaptured: ((UIImage) -> Void)?
    var onCancel: (() -> Void)?
    var labels = Labels(lang: .fr)

    private let captureSession = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer!
    private let photoOutput = AVCapturePhotoOutput()
    private var torchOn = false
    private var flashBtn: UIButton?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        setupCamera()
        setupOverlay()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        CaptureSessionStarter(session: captureSession).startInBackground()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        setTorch(on: false)
        captureSession.stopRunning()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    private func setupCamera() {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device) else { return }

        if captureSession.canAddInput(input) {
            captureSession.addInput(input)
        }

        if captureSession.canAddOutput(photoOutput) {
            captureSession.addOutput(photoOutput)
        }

        previewLayer = AVCaptureVideoPreviewLayer(session: captureSession)
        previewLayer.videoGravity = .resizeAspectFill
        previewLayer.frame = view.bounds
        view.layer.addSublayer(previewLayer)
    }

    private func setupOverlay() {
        let btnConfig = UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)

        // Shutter button — white circle
        let shutterBtn = UIButton(type: .system)
        shutterBtn.translatesAutoresizingMaskIntoConstraints = false
        shutterBtn.backgroundColor = .white
        shutterBtn.layer.cornerRadius = 36
        shutterBtn.layer.borderWidth = 4
        shutterBtn.layer.borderColor = UIColor.white.withAlphaComponent(0.4).cgColor
        shutterBtn.accessibilityLabel = labels.takePhoto
        shutterBtn.addTarget(self, action: #selector(shutterTapped), for: .touchUpInside)
        view.addSubview(shutterBtn)

        // Cancel button
        let cancelBtn = UIButton(type: .system)
        cancelBtn.translatesAutoresizingMaskIntoConstraints = false
        cancelBtn.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        cancelBtn.layer.cornerRadius = 24
        cancelBtn.layer.borderWidth = 1
        cancelBtn.layer.borderColor = UIColor.white.withAlphaComponent(0.4).cgColor
        cancelBtn.setImage(UIImage(systemName: "xmark", withConfiguration: btnConfig), for: .normal)
        cancelBtn.tintColor = .white
        cancelBtn.accessibilityLabel = labels.cancel
        cancelBtn.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        view.addSubview(cancelBtn)

        // Flash button
        let flashButton = UIButton(type: .system)
        flashButton.translatesAutoresizingMaskIntoConstraints = false
        flashButton.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        flashButton.layer.cornerRadius = 24
        flashButton.layer.borderWidth = 1
        flashButton.layer.borderColor = UIColor.white.withAlphaComponent(0.4).cgColor
        flashButton.setImage(UIImage(systemName: "bolt.slash.fill", withConfiguration: btnConfig), for: .normal)
        flashButton.tintColor = .white
        flashButton.accessibilityLabel = labels.flash
        flashButton.accessibilityValue = labels.onOff(false)
        flashButton.addTarget(self, action: #selector(flashTapped), for: .touchUpInside)
        view.addSubview(flashButton)
        self.flashBtn = flashButton

        NSLayoutConstraint.activate([
            shutterBtn.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            shutterBtn.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
            shutterBtn.widthAnchor.constraint(equalToConstant: 72),
            shutterBtn.heightAnchor.constraint(equalToConstant: 72),

            cancelBtn.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            cancelBtn.centerYAnchor.constraint(equalTo: shutterBtn.centerYAnchor),
            cancelBtn.widthAnchor.constraint(equalToConstant: 48),
            cancelBtn.heightAnchor.constraint(equalToConstant: 48),

            flashButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            flashButton.centerYAnchor.constraint(equalTo: shutterBtn.centerYAnchor),
            flashButton.widthAnchor.constraint(equalToConstant: 48),
            flashButton.heightAnchor.constraint(equalToConstant: 48),
        ])
    }

    @objc private func shutterTapped() {
        let settings = AVCapturePhotoSettings()
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    @objc private func cancelTapped() {
        setTorch(on: false)
        onCancel?()
    }

    @objc private func flashTapped() {
        torchOn.toggle()
        setTorch(on: torchOn)
        let iconName = torchOn ? "bolt.fill" : "bolt.slash.fill"
        let config = UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)
        flashBtn?.setImage(UIImage(systemName: iconName, withConfiguration: config), for: .normal)
        flashBtn?.tintColor = torchOn ? .yellow : .white
        flashBtn?.accessibilityValue = labels.onOff(torchOn)
    }

    private func setTorch(on: Bool) {
        guard let device = AVCaptureDevice.default(for: .video),
              device.hasTorch else { return }
        try? device.lockForConfiguration()
        device.torchMode = on ? .on : .off
        device.unlockForConfiguration()
    }
}

extension PhotoCaptureViewController: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let data = photo.fileDataRepresentation(),
              let image = UIImage(data: data) else { return }
        DispatchQueue.main.async { [weak self] in
            self?.setTorch(on: false)
            self?.captureSession.stopRunning()
            self?.onPhotoCaptured?(image)
        }
    }
}

// MARK: - Flow Layout (for allergen tag chips)

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrangeSubviews(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrangeSubviews(proposal: proposal, subviews: subviews)
        for (index, position) in result.positions.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y),
                                  proposal: .unspecified)
        }
    }

    private func arrangeSubviews(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, positions: [CGPoint]) {
        let maxWidth = proposal.width ?? .infinity
        var positions: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            positions.append(CGPoint(x: x, y: y))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }

        return (CGSize(width: maxWidth, height: y + rowHeight), positions)
    }
}
