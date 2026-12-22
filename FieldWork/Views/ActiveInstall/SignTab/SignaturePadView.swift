import SwiftUI
import PencilKit

extension PKDrawing {
    /// The drawing in the colors it was made with. Plain `image(from:scale:)` follows the phone's
    /// theme, and in dark mode swaps black ink for white and white for black.
    func imageInDrawnColors(from rect: CGRect, scale: CGFloat) -> UIImage {
        var result = UIImage()
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            result = image(from: rect, scale: scale)
        }
        return result
    }
}

struct SignaturePadView: UIViewRepresentable {
    @Binding var clearSignal: Int
    var onSignatureChanged: ((UIImage?) -> Void)?

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.drawingPolicy = .anyInput
        canvas.tool = PKInkingTool(.pen, color: .black, width: 3)
        canvas.backgroundColor = .white
        canvas.delegate = context.coordinator
        canvas.isOpaque = true
        // The pad is always white. In dark mode PencilKit would turn the black ink white: invisible.
        canvas.overrideUserInterfaceStyle = .light
        return canvas
    }

    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        if context.coordinator.lastClearSignal != clearSignal {
            context.coordinator.lastClearSignal = clearSignal
            uiView.drawing = PKDrawing()
            onSignatureChanged?(nil)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onSignatureChanged: onSignatureChanged)
    }

    class Coordinator: NSObject, PKCanvasViewDelegate {
        let onSignatureChanged: ((UIImage?) -> Void)?
        var lastClearSignal = 0

        init(onSignatureChanged: ((UIImage?) -> Void)?) {
            self.onSignatureChanged = onSignatureChanged
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            if canvasView.drawing.bounds.isEmpty {
                onSignatureChanged?(nil)
            } else {
                let scale = canvasView.window?.windowScene?.screen.scale ?? 2.0
                onSignatureChanged?(canvasView.drawing.imageInDrawnColors(from: canvasView.bounds, scale: scale))
            }
        }
    }
}
