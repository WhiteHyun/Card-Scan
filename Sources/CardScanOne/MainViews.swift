import SwiftUI

// MARK: - Card Scanner Selection View
struct CardScanSelectionView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showingRealtimeScanner = false
    @State private var showingImageScanner = false
    
    var onComplete: ((CardInfo) -> Void)?
    
    var body: some View {
        NavigationView {
            VStack(spacing: 32) {
                // 헤더
                VStack(spacing: 12) {
                    Image(systemName: "creditcard.fill")
                        .font(.system(size: 60))
                        .foregroundColor(.blue)
                    
                    Text("카드 정보 스캔")
                        .font(.title)
                        .fontWeight(.bold)
                    
                    Text("원하시는 스캔 방식을 선택하세요")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding(.top, 40)
                
                // 스캔 옵션
                VStack(spacing: 16) {
                    ScanOptionCard(
                        icon: "video.fill",
                        title: "실시간 카메라 스캔",
                        description: "카메라로 실시간 인식",
                        color: .blue
                    ) {
                        showingRealtimeScanner = true
                    }
                    
                    ScanOptionCard(
                        icon: "photo.fill",
                        title: "사진에서 스캔",
                        description: "갤러리에서 사진 선택",
                        color: .green
                    ) {
                        showingImageScanner = true
                    }
                }
                .padding(.horizontal)
                
                // 안내사항
                VStack(spacing: 16) {
                    InfoRow(icon: "checkmark.circle.fill", text: "카드 번호와 유효기간을 자동 인식", color: .blue)
                    InfoRow(icon: "lock.shield.fill", text: "안전한 로컬 처리 (서버 전송 없음)", color: .green)
                    InfoRow(icon: "bolt.fill", text: "빠르고 정확한 인식", color: .orange)
                }
                .padding(.horizontal)
                
                Spacer()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("닫기") {
                        dismiss()
                    }
                }
            }
            .fullScreenCover(isPresented: $showingRealtimeScanner) {
                RealtimeCardScannerView { cardInfo in
                    onComplete?(cardInfo)
                    dismiss()
                }
            }
            .sheet(isPresented: $showingImageScanner) {
                ImageCardScannerView { cardInfo in
                    onComplete?(cardInfo)
                    dismiss()
                }
            }
        }
    }
}

// MARK: - Scan Option Card
struct ScanOptionCard: View {
    let icon: String
    let title: String
    let description: String
    let color: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 32))
                    .foregroundColor(.white)
                    .frame(width: 60, height: 60)
                    .background(color)
                    .cornerRadius(12)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .foregroundColor(.primary)
                    
                    Text(description)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .foregroundColor(.secondary)
            }
            .padding()
            .background(Color.gray.opacity(0.1))
            .cornerRadius(16)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - Info Row
struct InfoRow: View {
    let icon: String
    let text: String
    let color: Color
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(color)
                .font(.title3)
            
            Text(text)
                .font(.subheadline)
                .foregroundColor(.primary)
            
            Spacer()
        }
        .padding()
        .background(color.opacity(0.1))
        .cornerRadius(12)
    }
}

// MARK: - Payment View Example
public struct PaymentView: View {
    @State private var cardNumber = ""
    @State private var expiryDate = ""
    @State private var cvv = ""
    @State private var showingCardScanner = false
    @State private var showSuccessAlert = false
    @State private var animateFields = false
    
    public init() {
        
    }
    public var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 24) {
                    // 헤더
                    VStack(spacing: 8) {
                        Text("결제 정보 입력")
                            .font(.title2)
                            .fontWeight(.bold)
                        
                        Text("안전한 결제를 위해 카드 정보를 입력하세요")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 20)
                    
                    // 카드 정보 입력 폼
                    VStack(spacing: 16) {
                        CustomTextField(
                            icon: "creditcard",
                            placeholder: "카드 번호",
                            text: $cardNumber,
                            keyboardType: .numberPad,
                            animate: animateFields
                        )
                        
                        HStack(spacing: 12) {
                            CustomTextField(
                                icon: "calendar",
                                placeholder: "MM/YY",
                                text: $expiryDate,
                                animate: animateFields
                            )
                            
                            CustomTextField(
                                icon: "lock.fill",
                                placeholder: "CVV",
                                text: $cvv,
                                keyboardType: .numberPad,
                                isSecure: true
                            )
                        }
                    }
                    .padding(.horizontal)
                    
                    // 카드 스캔 버튼
                    Button(action: {
                        showingCardScanner = true
                    }) {
                        HStack {
                            Image(systemName: "camera.fill")
                            Text("카드 스캔하기")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                    }
                    .padding(.horizontal)
                    
                    // 안내사항
                    VStack(alignment: .leading, spacing: 12) {
                        Text("안전한 결제")
                            .font(.headline)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            SecurityInfoRow(icon: "lock.shield.fill", text: "SSL 암호화 통신")
                            SecurityInfoRow(icon: "checkmark.seal.fill", text: "PCI DSS 인증")
                            SecurityInfoRow(icon: "eye.slash.fill", text: "카드 정보 저장하지 않음")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color.blue.opacity(0.1))
                    .cornerRadius(12)
                    .padding(.horizontal)
                    
                    // 결제 버튼
                    Button(action: processPayment) {
                        HStack {
                            Image(systemName: "checkmark.circle.fill")
                            Text("결제하기")
                                .fontWeight(.bold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(cardNumber.isEmpty || expiryDate.isEmpty || cvv.isEmpty ? Color.gray : Color.green)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                    }
                    .disabled(cardNumber.isEmpty || expiryDate.isEmpty || cvv.isEmpty)
                    .padding(.horizontal)
                    .padding(.bottom, 32)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showingCardScanner) {
                CardScanSelectionView { cardInfo in
                    updateCardInfo(cardInfo)
                }
            }
            .alert("결제 완료", isPresented: $showSuccessAlert) {
                Button("확인", role: .cancel) {}
            } message: {
                Text("카드 정보가 성공적으로 입력되었습니다.")
            }
        }
    }
    
    private func updateCardInfo(_ cardInfo: CardInfo) {
        withAnimation(.spring()) {
            if let number = cardInfo.number {
                cardNumber = number
            }
            
            if let expiry = cardInfo.expiryDate {
                expiryDate = expiry
            }
            
            animateFields = true
        }
        
        HapticFeedback.success()
        showSuccessAlert = true
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            withAnimation {
                animateFields = false
            }
        }
    }
    
    private func processPayment() {
        // 결제 처리 로직
        print("Processing payment...")
        print("Card: \(cardNumber)")
        print("Expiry: \(expiryDate)")
        print("CVV: \(cvv)")
    }
}

// MARK: - Custom Text Field
struct CustomTextField: View {
    let icon: String
    let placeholder: String
    @Binding var text: String
    var keyboardType: UIKeyboardType = .default
    var isSecure: Bool = false
    var animate: Bool = false
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(.gray)
                .frame(width: 24)
            
            if isSecure {
                SecureField(placeholder, text: $text)
            } else {
                TextField(placeholder, text: $text)
                    .keyboardType(keyboardType)
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.gray.opacity(0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(animate ? Color.green : Color.clear, lineWidth: 2)
                )
        )
    }
}

// MARK: - Security Info Row
struct SecurityInfoRow: View {
    let icon: String
    let text: String
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundColor(.blue)
                .font(.caption)
            
            Text(text)
                .font(.caption)
                .foregroundColor(.primary)
        }
    }
}

// MARK: - Preview
#Preview {
    PaymentView()
}

#Preview {
    CardScanSelectionView()
}
