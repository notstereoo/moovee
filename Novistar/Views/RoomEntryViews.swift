import SwiftUI

/// Приглашение в комнату: висит сверху, пока не ответят.
struct RoomInviteBanner: View {
    let center: RoomCenter

    var body: some View {
        Group {
            if let invite = center.invites.first {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        RoomAvatar(center: center, name: invite.name, path: invite.avatarPath, size: 40)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(invite.name) invited you to a room").font(.subheadline.weight(.semibold))
                            Text("Pick a movie together").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 10) {
                        Button {
                            Task { await center.decline(invite) }
                        } label: {
                            Text("Decline").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PrimaryButtonStyle(dimmed: true))
                        Button {
                            Task { await center.accept(invite) }
                        } label: {
                            Text("Join").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.primary)
                    }
                }
                .padding(14)
                .modifier(BannerGlass())
                .padding(.horizontal, 12)
                .transition(.move(edge: .top).combined(with: .opacity))
                .accessibilityElement(children: .contain)
            }
        }
        .animation(.snappy, value: center.invites.first?.id)
    }
}

private struct BannerGlass: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background(.regularMaterial, in: shape)
        }
    }
}

/// Кнопка «⋯» на стартовом экране Discovery.
struct RoomMenuButton: View {
    let center: RoomCenter
    @State private var joining = false

    var body: some View {
        Menu {
            Button { Task { await center.create() } } label: {
                Label("Create a Room", systemImage: "person.3.fill")
            }
            Button { joining = true } label: {
                Label("Join a Room", systemImage: "number")
            }
        } label: {
            Image(systemName: "ellipsis").font(.title2).foregroundStyle(Color.primary)
                .frame(width: 44, height: 44).glassCircle()
        }
        .disabled(center.isBusy)
        .accessibilityLabel("Rooms")
        .padding(.trailing, 16)
        .padding(.top, 0.3)
        .sheet(isPresented: $joining) { JoinRoomSheet(center: center) }
    }
}

private struct JoinRoomSheet: View {
    let center: RoomCenter
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 18) {
            Text("Join a Room").font(.title2.bold())
            Text("Enter the 6-digit code").font(.subheadline).foregroundStyle(.secondary)
            TextField("000000", text: $code)
                .keyboardType(.numberPad)
                .font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit()
                .multilineTextAlignment(.center)
                .focused($focused)
                .accessibilityLabel("Room code")
            Button {
                Task { if await center.join(code: code) { dismiss() } }
            } label: {
                Text("Join").font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary).controlSize(.large)
            .disabled(code.count != RoomRules.codeLength || center.isBusy)
        }
        .padding(24)
        .frame(maxHeight: .infinity, alignment: .top)
        // Ошибка входа должна быть видна поверх листа.
        .overlay(alignment: .bottom) { ToastHost(bottom: 12) }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .onAppear { focused = true }
        .onChange(of: code) { _, new in
            let digits = String(new.filter(\.isASCII).filter(\.isNumber).prefix(RoomRules.codeLength))
            if digits != new { code = digits }
        }
    }
}
