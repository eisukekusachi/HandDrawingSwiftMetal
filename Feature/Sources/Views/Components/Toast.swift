//
//  Created by Eisuke Kusachi
//

import SwiftUI
import UIKit

struct Toast: View {

    let message: ToastMessage
    var onDismiss: () -> Void = {}

    @State private var isVisible = false
    @State private var isRemoving = false
    @State private var hideTask: Task<Void, Never>?

    var body: some View {
        HStack(alignment: .center, spacing: 18) {
            if let icon = message.icon {
                Image(uiImage: icon)
                    .resizable()
                    .renderingMode(.template)
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
            }

            Text(message.title)
                .font(.custom("Helvetica", size: 16))
                .foregroundStyle(.white)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(white: 0, opacity: 0.78))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .opacity(isVisible ? 1 : 0)
        .offset(y: isVisible ? 0 : 40)
        .onTapGesture {
            dismiss()
        }
        .onAppear {
            withAnimation(.easeIn(duration: 0.15)) {
                isVisible = true
            }
            hideTask = Task {
                try? await Task.sleep(
                    nanoseconds: UInt64(
                        (max(0, 0.15 + message.duration)) * 1_000_000_000
                    )
                )
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    dismiss()
                }
            }
        }
        .onDisappear {
            hideTask?.cancel()
        }
    }
}

private extension Toast {
    func dismiss() {
        guard !isRemoving else { return }
        isRemoving = true
        hideTask?.cancel()

        withAnimation(.easeOut(duration: 0.2)) {
            isVisible = false
        }
        hideTask = Task {
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                onDismiss()
            }
        }
    }
}

#Preview("Default") {
    ZStack {
        Toast(message: .success)
        .padding(.horizontal)
        .padding(.bottom, 8)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }
}

#Preview("Long Message") {
    ZStack {
        Toast(
            message: .init(
                title: "LongMessage LongMessage LongMessage LongMessage LongMessage LongMessage LongMessage LongMessage LongMessage LongMessage LongMessage LongMessage LongMessage LongMessage LongMessage LongMessage LongMessage LongMessage LongMessage LongMessage ",
                icon: UIImage(systemName: "hand.thumbsup.fill")
            )
        )
        .padding(.horizontal)
        .padding(.bottom, 8)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }
}
