import SwiftUI
#if canImport(UIKit)
import UIKit

private final class InteractivePopGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    weak var navigationController: UINavigationController?

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let nav = navigationController else { return false }
        return nav.viewControllers.count > 1
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        false
    }
}

private struct InteractivePopGestureEnabler: UIViewControllerRepresentable {
    let isEnabled: Bool

    func makeUIViewController(context: Context) -> UIViewController {
        PopEnablerController(isEnabled: isEnabled)
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        if let ctrl = uiViewController as? PopEnablerController {
            ctrl.isPopEnabled = isEnabled
            ctrl.applyPopConfiguration()
        }
    }

    private final class PopEnablerController: UIViewController {
        var isPopEnabled: Bool
        private let popDelegate = InteractivePopGestureDelegate()

        init(isEnabled: Bool) {
            self.isPopEnabled = isEnabled
            super.init(nibName: nil, bundle: nil)
        }

        required init?(coder: NSCoder) { fatalError() }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            applyPopConfiguration()
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            applyPopConfiguration()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            applyPopConfiguration()
            DispatchQueue.main.async { [weak self] in
                self?.applyPopConfiguration()
            }
        }

        func applyPopConfiguration() {
            guard let nav = navigationController else { return }
            nav.interactivePopGestureRecognizer?.isEnabled = isPopEnabled
            if isPopEnabled {
                popDelegate.navigationController = nav
                nav.interactivePopGestureRecognizer?.delegate = popDelegate
            }
        }
    }
}
#endif

// MARK: - Universal SwiftUI Edge Swipe-Back Modifier (Native Interactive Pop + Smooth Finger-Tracking Fallback)
public struct SwipeBackModifier: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    private let useNativePop: Bool
    private let onBack: (() -> Void)?

    @State private var dragOffset: CGFloat = 0
    @State private var isEdgeDragging: Bool = false

    public init(useNativePop: Bool = false, onBack: (() -> Void)? = nil) {
        self.useNativePop = useNativePop
        self.onBack = onBack
    }

    public func body(content: Content) -> some View {
        if onBack == nil || useNativePop {
            content
                #if canImport(UIKit)
                .background(InteractivePopGestureEnabler(isEnabled: true))
                #endif
        } else if let onBack = onBack {
            content
                .offset(x: dragOffset)
                .shadow(color: Color.black.opacity(dragOffset > 2 ? 0.32 : 0), radius: 14, x: -6, y: 0)
                #if canImport(UIKit)
                .background(InteractivePopGestureEnabler(isEnabled: false))
                #endif
                .simultaneousGesture(
                    DragGesture(minimumDistance: 12, coordinateSpace: .global)
                        .onChanged { value in
                            if !isEdgeDragging {
                                guard value.startLocation.x < 45,
                                      value.translation.width > 8,
                                      value.translation.width > abs(value.translation.height) * 1.2 else {
                                    return
                                }
                                isEdgeDragging = true
                            }
                            dragOffset = max(0, value.translation.width)
                        }
                        .onEnded { value in
                            guard isEdgeDragging else { return }
                            isEdgeDragging = false
                            let shouldPop = value.translation.width > 85 || value.predictedEndTranslation.width > 170
                            if shouldPop {
                                #if canImport(UIKit)
                                let targetX = UIScreen.main.bounds.width
                                #else
                                let targetX: CGFloat = 420
                                #endif
                                withAnimation(.easeOut(duration: 0.16)) {
                                    dragOffset = targetX
                                }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                    var t = Transaction()
                                    t.disablesAnimations = true
                                    withTransaction(t) {
                                        dragOffset = 0
                                    }
                                    onBack()
                                }
                            } else {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                    dragOffset = 0
                                }
                            }
                        }
                )
        }
    }
}

extension View {
    public func enableSwipeBack(useNativePop: Bool = false, onBack: (() -> Void)? = nil) -> some View {
        self.modifier(SwipeBackModifier(useNativePop: useNativePop, onBack: onBack))
    }
}
