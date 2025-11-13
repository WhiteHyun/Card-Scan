import SwiftUI
import AVFoundation
import Vision

// MARK: - Camera View Representable
struct CameraView: UIViewControllerRepresentable {
    @ObservedObject var viewModel: CardScannerViewModel
    var onComplete: (() -> Void)?
    
    func makeUIViewController(context: Context) -> CameraViewController {
        let controller = CameraViewController()
        controller.delegate = context.coordinator
        return controller
    }
    
    func updateUIViewController(_ uiViewController: CameraViewController, context: Context) {
        // 업데이트 필요 시 처리
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel, onComplete: onComplete)
    }
    
    final class Coordinator: NSObject, CameraViewControllerDelegate {
        let viewModel: CardScannerViewModel
        let onComplete: (() -> Void)?
        
        init(viewModel: CardScannerViewModel, onComplete: (() -> Void)?) {
            self.viewModel = viewModel
            self.onComplete = onComplete
        }
        
        func didDetectCardNumber(_ number: String) {
            viewModel.updateCardNumber(number)
            checkCompletion()
        }
        
        func didDetectExpiryDate(_ date: String) {
            viewModel.updateExpiryDate(date)
            checkCompletion()
        }
        
        private func checkCompletion() {
            if viewModel.cardInfo.isComplete {
                HapticFeedback.success()
                onComplete?()
            }
        }
    }
}

// MARK: - Camera View Controller Delegate

@MainActor
protocol CameraViewControllerDelegate: AnyObject {
    func didDetectCardNumber(_ number: String)
    func didDetectExpiryDate(_ date: String)
}

// MARK: - Camera View Controller
final class CameraViewController: UIViewController {
    
    weak var delegate: CameraViewControllerDelegate?
    
    nonisolated(unsafe) private let captureSession = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var detectedCardNumber: String?
    private var detectedExpiryDate: String?
    private var isProcessing = false
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupCamera()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        Task.detached { [weak self] in
            self?.captureSession.startRunning()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }
    
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        captureSession.stopRunning()
    }
    
    private func setupCamera() {
        captureSession.beginConfiguration()
        captureSession.sessionPreset = .photo

        guard let captureDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: captureDevice) else {
            return
        }
        
        captureSession.addInput(input)
        
        let videoOutput = AVCaptureVideoDataOutput()
        videoOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "videoQueue"))
        videoOutput.alwaysDiscardsLateVideoFrames = true

        if captureSession.canAddOutput(videoOutput) {
            captureSession.addOutput(videoOutput)
        }

        previewLayer = AVCaptureVideoPreviewLayer(session: captureSession)
        previewLayer?.videoGravity = .resizeAspectFill
        previewLayer?.frame = view.bounds
        
        if let previewLayer = previewLayer {
            view.layer.addSublayer(previewLayer)
        }
        captureSession.commitConfiguration()
    }
    
    private func processImage(_ image: UIImage) {
        guard !isProcessing else { return }
        guard detectedCardNumber == nil || detectedExpiryDate == nil else { return }
        
        isProcessing = true
        
        guard let cgImage = image.cgImage else {
            isProcessing = false
            return
        }
        
        let request = VNRecognizeTextRequest { [weak self] request, error in
            guard let self,
                  let observations = request.results as? [VNRecognizedTextObservation] else {
                self?.isProcessing = false
                return
            }
            
            self.extractCardInfo(from: observations)
            self.isProcessing = false
        }
        
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([request])
    }
    
    private func extractCardInfo(from observations: [VNRecognizedTextObservation]) {
        for observation in observations {
            guard let topCandidate = observation.topCandidates(1).first else { continue }
            let text = topCandidate.string.replacingOccurrences(of: " ", with: "")
            
            if detectedCardNumber == nil,
               let number = CardValidator.extractCardNumber(from: text) {
                detectedCardNumber = number
                Task { @MainActor in
                    self.delegate?.didDetectCardNumber(number)
                }
            }
            
            if detectedExpiryDate == nil,
               let expiry = CardValidator.extractExpiryDate(from: text) {
                detectedExpiryDate = expiry
                Task { @MainActor in
                    self.delegate?.didDetectExpiryDate(expiry)
                }
            }
            
            if detectedCardNumber != nil && detectedExpiryDate != nil {
                break
            }
        }
    }
    // 무거운 처리를 도와줄 순수 함수(Nonisolated / UI 미캡처)
    nonisolated static func recognize(from cgImage: CGImage) async -> (String?, String?) {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([request])

        guard let obs = request.results else {
            return (nil, nil)
        }

        var number: String?
        var expiry: String?

        var digitGroups: [String] = [] // 4자리 숫자 그룹 수집
        var lastValidIndex: Int? = nil // 마지막으로 유효했던 인덱스

        obs.enumerated().forEach { index, value in
            guard let text = value.topCandidates(1).first?.string else {
                return
            }
            print("\(index): \(text)")
        }

        for (index, o) in obs.enumerated() {
            guard let text = o.topCandidates(1).first?.string else {
                continue
            }

            let normalized = text.replacingOccurrences(of: " ", with: "")

            // 1. 먼저 전체 카드 번호 추출 시도
            if number == nil {
                number = CardValidator.extractCardNumber(from: normalized)
            }

            // 2. 4자리 숫자 그룹 수집 (카드 번호가 여러 줄인 경우)
            if number == nil {
                let digitsOnly = text.filter { $0.isNumber }
                if digitsOnly.count == 4 {
                    let fourDigits = digitsOnly
                    // 인덱스 연속성 확인
                    if let lastIndex = lastValidIndex {
                        if index != lastIndex + 1 {
                            // 인덱스가 연속되지 않으면 초기화
                            digitGroups.removeAll()
                            digitGroups.append(fourDigits)
                            lastValidIndex = index
                        } else {
                            // 연속된 인덱스면 추가
                            digitGroups.append(fourDigits)
                            lastValidIndex = index
                        }
                    } else {
                        // 첫 번째 그룹
                        digitGroups.append(fourDigits)
                        lastValidIndex = index
                    }

                    // 4개의 연속된 그룹이 모였을 때 검증
                    if digitGroups.count == 4 {
                        let combined = digitGroups.joined()
                        if let validNumber = CardValidator.extractCardNumber(from: combined) {
                            number = validNumber
                            digitGroups.removeAll()
                            lastValidIndex = nil
                        } else {
                            // 검증 실패 - 첫 번째 제거하고 계속
                            digitGroups.removeFirst()
                            if let first = lastValidIndex {
                                lastValidIndex = first + 1
                            }
                        }
                    }
                }
            }

            // 3. 유효기간 추출
            if expiry == nil {
                expiry = CardValidator.extractExpiryDate(from: normalized)
            }

            if number != nil && expiry != nil { break }
        }

        return (number, expiry)
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate
extension CameraViewController: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        // 1) 델리게이트 큐에서 sampleBuffer를 즉시 소모 → CGImage까지 만든다.
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        let context = CIContext()
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else { return }

        // 2) 이제부터는 sampleBuffer를 건드리지 않는다(캡처 금지).
        //    상태 게이트/결과 반영은 메인에서, 무거운 OCR은 백그라운드에서.
        Task { @MainActor in
            // 메인에서 상태 게이트
            guard (self.detectedCardNumber == nil || self.detectedExpiryDate == nil),
                  !self.isProcessing else { return }
            self.isProcessing = true

            // 3) 무거운 인식은 메인 밖에서 실행 (self 미캡처)
            let (number, expiry) = await Task.detached { () -> (String?, String?) in
                await CameraViewController.recognize(from: cgImage) // nonisolated 함수
            }.value

            // 4) 결과 반영/델리게이트 호출은 메인
            if let n = number {
                self.detectedCardNumber = n
                self.delegate?.didDetectCardNumber(n)
            }
            if let e = expiry {
                self.detectedExpiryDate = e
                self.delegate?.didDetectExpiryDate(e)
            }
            self.isProcessing = false
        }
    }
}

// MARK: - Real-time Card Scanner View
struct RealtimeCardScannerView: View {
    @StateObject private var viewModel = CardScannerViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var showingResult = false
    
    var onComplete: ((CardInfo) -> Void)?
    
    var body: some View {
        ZStack {
            // 카메라 뷰
            CameraView(viewModel: viewModel) {
                showingResult = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    onComplete?(viewModel.cardInfo)
                    dismiss()
                }
            }
            .edgesIgnoringSafeArea(.all)
            
            // 오버레이
            VStack {
                // 상단 안내 메시지
                Text("카드를 프레임 안에 위치시켜주세요")
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding()
                    .background(Color.black.opacity(0.7))
                    .cornerRadius(12)
                    .padding(.top, 50)
                
                Spacer()
                
                // 중앙 프레임
                RoundedRectangle(cornerRadius: 16)
                    .stroke(viewModel.cardInfo.isComplete ? Color.green : Color.blue, lineWidth: 3)
                    .frame(width: UIScreen.main.bounds.width * 0.85,
                           height: UIScreen.main.bounds.width * 0.85 * 0.63)
                
                Spacer()
                
                // 하단 결과 표시
                if viewModel.cardInfo.number != nil || viewModel.cardInfo.expiryDate != nil {
                    VStack(alignment: .leading, spacing: 8) {
                        if let number = viewModel.cardInfo.number {
                            HStack {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.green)
                                Text("카드번호: \(number)")
                                    .font(.subheadline)
                            }
                        }
                        
                        if let expiry = viewModel.cardInfo.expiryDate {
                            HStack {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.green)
                                Text("유효기간: \(expiry)")
                                    .font(.subheadline)
                            }
                        }
                    }
                    .foregroundColor(.white)
                    .padding()
                    .background(Color.black.opacity(0.8))
                    .cornerRadius(12)
                    .padding(.bottom, 50)
                }
            }
            
            // 완료 애니메이션
            if showingResult {
                VStack(spacing: 20) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 80))
                        .foregroundColor(.green)
                    
                    Text("스캔 완료!")
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                }
                .padding(40)
                .background(Color.black.opacity(0.9))
                .cornerRadius(20)
                .transition(.scale.combined(with: .opacity))
            }
            
            // 닫기 버튼
            VStack {
                HStack {
                    Spacer()
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title)
                            .foregroundColor(.white)
                            .padding()
                            .background(Color.black.opacity(0.5))
                            .clipShape(Circle())
                    }
                    .padding()
                }
                Spacer()
            }
        }
        .animation(.easeInOut, value: showingResult)
    }
}

// MARK: - Preview
struct RealtimeCardScannerView_Previews: PreviewProvider {
    static var previews: some View {
        RealtimeCardScannerView()
    }
}
