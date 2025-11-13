import SwiftUI
import PhotosUI
import Vision

// MARK: - Image Picker Representable
struct ImagePicker: UIViewControllerRepresentable {
    @Binding var selectedImage: UIImage?
    @Environment(\.dismiss) private var dismiss
    
    var sourceType: UIImagePickerController.SourceType = .photoLibrary
    
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = sourceType
        picker.delegate = context.coordinator
        return picker
    }
    
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: ImagePicker
        
        init(_ parent: ImagePicker) {
            self.parent = parent
        }
        
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.selectedImage = image
            }
            parent.dismiss()
        }
        
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

// MARK: - Image Card Scanner View
struct ImageCardScannerView: View {
    @StateObject private var viewModel = CardScannerViewModel()
    @Environment(\.dismiss) private var dismiss
    
    @State private var selectedImage: UIImage?
    @State private var showingImagePicker = false
    @State private var showingSourceSelection = false
    @State private var sourceType: UIImagePickerController.SourceType = .photoLibrary
    @State private var isProcessing = false
    
    var onComplete: ((CardInfo) -> Void)?
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    // 이미지 표시 영역
                    imageDisplaySection
                    
                    // 선택 버튼
                    selectImageButton
                    
                    // 결과 표시 영역
                    resultSection
                    
                    // 확인 버튼
                    if viewModel.cardInfo.isComplete {
                        confirmButton
                    }
                }
                .padding()
            }
            .navigationTitle("카드 정보 인식")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("취소") {
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showingImagePicker) {
                ImagePicker(selectedImage: $selectedImage, sourceType: sourceType)
            }
            .confirmationDialog("사진 선택", isPresented: $showingSourceSelection) {
                Button("카메라") {
                    sourceType = .camera
                    showingImagePicker = true
                }
                Button("사진 라이브러리") {
                    sourceType = .photoLibrary
                    showingImagePicker = true
                }
                Button("취소", role: .cancel) {}
            }
            .onChange(of: selectedImage) { newImage in
                if let image = newImage {
                    processImage(image)
                }
            }
            .alert("알림", isPresented: $viewModel.showAlert) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(viewModel.alertMessage)
            }
        }
    }
    
    // MARK: - View Components
    
    private var imageDisplaySection: some View {
        Group {
            if let image = selectedImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 300)
                    .cornerRadius(12)
                    .shadow(radius: 5)
            } else {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: 250)
                    .overlay(
                        VStack(spacing: 12) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.system(size: 60))
                                .foregroundColor(.gray)
                            Text("카드 사진을 선택하세요")
                                .font(.subheadline)
                                .foregroundColor(.gray)
                        }
                    )
            }
        }
    }
    
    private var selectImageButton: some View {
        Button(action: {
            showingSourceSelection = true
        }) {
            HStack {
                Image(systemName: "photo.on.rectangle")
                Text("카드 사진 선택")
                    .fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(Color.blue)
            .foregroundColor(.white)
            .cornerRadius(12)
        }
    }
    
    private var resultSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("인식 결과")
                .font(.headline)
            
            if isProcessing {
                HStack {
                    ProgressView()
                    Text("카드 정보를 인식하는 중...")
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding()
            } else if viewModel.cardInfo.number != nil || viewModel.cardInfo.expiryDate != nil {
                VStack(spacing: 12) {
                    ResultRow(
                        icon: viewModel.cardInfo.number != nil ? "checkmark.circle.fill" : "xmark.circle.fill",
                        iconColor: viewModel.cardInfo.number != nil ? .green : .red,
                        title: "카드번호",
                        value: viewModel.cardInfo.number ?? "인식 실패"
                    )
                    
                    ResultRow(
                        icon: viewModel.cardInfo.expiryDate != nil ? "checkmark.circle.fill" : "xmark.circle.fill",
                        iconColor: viewModel.cardInfo.expiryDate != nil ? .green : .red,
                        title: "유효기간",
                        value: viewModel.cardInfo.expiryDate ?? "인식 실패"
                    )
                }
                .padding()
                .background(Color.gray.opacity(0.1))
                .cornerRadius(12)
            } else {
                Text("카드 사진을 선택하면 자동으로 인식됩니다.")
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding()
            }
            
            // 인식된 텍스트 표시 (디버깅용)
            if !viewModel.detectedTexts.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("인식된 전체 텍스트")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(viewModel.detectedTexts, id: \.self) { text in
                                Text(text)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .frame(maxHeight: 100)
                }
                .padding()
                .background(Color.gray.opacity(0.05))
                .cornerRadius(8)
            }
        }
    }
    
    private var confirmButton: some View {
        Button(action: {
            HapticFeedback.success()
            onComplete?(viewModel.cardInfo)
            dismiss()
        }) {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                Text("확인")
                    .fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(Color.green)
            .foregroundColor(.white)
            .cornerRadius(12)
        }
    }
    
    // MARK: - Image Processing
    
    private func processImage(_ image: UIImage) {
        isProcessing = true
        viewModel.reset()
        
        guard let cgImage = image.cgImage else {
            isProcessing = false
            viewModel.showMessage("이미지를 처리할 수 없습니다.")
            return
        }
        
        let request = VNRecognizeTextRequest { request, error in
            DispatchQueue.main.async {
                isProcessing = false
                
                if let error = error {
                    viewModel.showMessage("텍스트 인식 실패: \(error.localizedDescription)")
                    return
                }
                
                guard let observations = request.results as? [VNRecognizedTextObservation] else {
                    viewModel.showMessage("텍스트를 찾을 수 없습니다.")
                    return
                }
                
                extractCardInfo(from: observations)
            }
        }
        
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        
        DispatchQueue.global(qos: .userInitiated).async {
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try? handler.perform([request])
        }
    }
    
    private func extractCardInfo(from observations: [VNRecognizedTextObservation]) {
        var detectedTexts: [String] = []
        
        for observation in observations {
            guard let topCandidate = observation.topCandidates(1).first else { continue }
            detectedTexts.append(topCandidate.string)
        }
        Task { @MainActor in
            viewModel.detectedTexts = detectedTexts
            
            for text in detectedTexts {
                let cleanText = text.replacingOccurrences(of: " ", with: "")
                
                if viewModel.cardInfo.number == nil,
                   let number = CardValidator.extractCardNumber(from: cleanText) {
                    viewModel.updateCardNumber(number)
                }
                
                if viewModel.cardInfo.expiryDate == nil,
                   let expiry = CardValidator.extractExpiryDate(from: cleanText) {
                    viewModel.updateExpiryDate(expiry)
                }
            }
            
            if viewModel.cardInfo.isComplete {
                HapticFeedback.success()
            } else if viewModel.cardInfo.number == nil && viewModel.cardInfo.expiryDate == nil {
                HapticFeedback.error()
                viewModel.showMessage("카드 정보를 인식하지 못했습니다. 다시 시도해주세요.")
            } else {
                HapticFeedback.warning()
            }
        }
    }
}

// MARK: - Result Row Component
struct ResultRow: View {
    let icon: String
    let iconColor: Color
    let title: String
    let value: String
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(iconColor)
                .font(.title3)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(value)
                    .font(.body)
                    .fontWeight(.medium)
            }
            
            Spacer()
        }
    }
}

// MARK: - Preview
struct ImageCardScannerView_Previews: PreviewProvider {
    static var previews: some View {
        ImageCardScannerView()
    }
}
