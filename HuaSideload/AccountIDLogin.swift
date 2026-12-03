import SwiftUI
import WebKit

// Sign-in sheet for AccountIDCookie (PairingSetup.swift): the user signs in to Huawei, the app reads the account ID

struct AccountIDLoginView: View {
    let onFound: (String) -> Void
    let onCancel: () -> Void

    var body: some View {
        NavigationStack {
            AccountIDWebView(onFound: onFound)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(L("Sign in to Huawei", "Huawei'ye giriş yap"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(L("Cancel", "Vazgeç"), action: onCancel) }
                }
                .safeAreaInset(edge: .top) {
                    Text(L("Sign in with the Huawei account your watch uses. HuaSideload only reads the account number; your password stays with Huawei.",
                           "Saatinin bağlı olduğu Huawei hesabıyla giriş yap. HuaSideload sadece hesap numarasını okur; şifren Huawei'de kalır."))
                        .font(.footnote).foregroundStyle(.secondary)
                        .padding(.horizontal).padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.bar)
                }
        }
    }
}

private struct AccountIDWebView: UIViewRepresentable {
    let onFound: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFound: onFound) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.navigationDelegate = context.coordinator
        web.load(URLRequest(url: AccountIDCookie.startURL))
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        let onFound: (String) -> Void
        private var done = false

        init(onFound: @escaping (String) -> Void) { self.onFound = onFound }

        // After each page load, look for the account cookie
        func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
            web.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
                guard let self, !self.done,
                      let id = AccountIDCookie.accountID(in: cookies.map { ($0.name, $0.domain, $0.value) }) else { return }
                self.done = true
                DispatchQueue.main.async { self.onFound(id) }
            }
        }
    }
}
