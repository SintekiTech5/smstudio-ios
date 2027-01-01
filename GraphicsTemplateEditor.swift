import SwiftUI
import UIKit

struct GraphicsTemplateThumbnailView: View {
    let template: GraphicsTemplate
    @ObservedObject var manager: GraphicsTemplateManager

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            if let background = template.backgroundColor {
                context.fill(Path(CGRect(origin: .zero, size: size)),
                             with: .color(Color(argb: background)))
            }
            for element in template.elements where element.visible {
                let rect = CGRect(
                    x: CGFloat(element.x) * size.width,
                    y: CGFloat(element.y) * size.height,
                    width: CGFloat(element.width) * size.width,
                    height: CGFloat(element.height) * size.height
                )
                if element.type == "watermark",
                   let path = element.imageFile,
                   let url = manager.imageURL(for: path),
                   let image = UIImage(contentsOfFile: url.path) {
                    context.draw(context.resolve(Image(uiImage: image)), in: rect)
                } else if element.type == "panel" || element.type == "shape" {
                    let path: Path
                    if element.shapeStyle == "ellipse" {
                        path = Ellipse().path(in: rect)
                    } else if element.shapeStyle == "rectangle" {
                        path = Path(rect)
                    } else {
                        path = RoundedRectangle(cornerRadius: 6).path(in: rect)
                    }
                    context.fill(
                        path,
                        with: .color(Color(argb: element.colorHex).opacity(element.opacity))
                    )
                    if !element.text.isEmpty {
                        context.draw(
                            Text(element.text)
                                .font(.system(size: max(7, CGFloat(element.textSize) * size.width / 1920)))
                                .foregroundColor(.white),
                            in: rect.insetBy(dx: 4, dy: 2)
                        )
                    }
                } else {
                    context.draw(
                        Text(element.type == "qr" ? "QR" : element.text)
                            .font(.system(size: max(8, CGFloat(element.textSize) * size.width / 1920),
                                          weight: element.fontBold ? .bold : .regular))
                            .foregroundColor(Color(argb: element.colorHex).opacity(element.opacity)),
                        in: rect
                    )
                }
            }
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

struct GraphicsTemplateEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var manager: GraphicsTemplateManager
    @State private var template: GraphicsTemplate
    @State private var selectedElementID: UUID?
    @State private var dragOrigins: [UUID: GraphicsElement] = [:]
    @State private var resizeOrigins: [UUID: GraphicsElement] = [:]

    init(template: GraphicsTemplate, manager: GraphicsTemplateManager) {
        self.manager = manager
        _template = State(initialValue: template)
        _selectedElementID = State(initialValue: template.elements.first?.id)
    }

    var body: some View {
        NavigationView {
            Form {
                Section("Template") {
                    TextField("Title", text: $template.title)
                    Picker("Category", selection: $template.category) {
                        ForEach(GraphicsTemplateCategory.allCases) { category in
                            Text(category.title).tag(category.rawValue)
                        }
                        if !GraphicsTemplateCategory.allCases.contains(where: {
                            $0.rawValue == template.category
                        }) {
                            Text(template.category).tag(template.category)
                        }
                    }
                    Picker("Behavior", selection: $template.behavior) {
                        ForEach(
                            ["static", "ticker", "date-time", "countdown", "credits",
                             "sponsor-rotation", "slide-rotation", "animated-background"],
                            id: \.self
                        ) { behavior in
                            Text(behavior.replacingOccurrences(of: "-", with: " ").capitalized)
                                .tag(behavior)
                        }
                    }
                    if ["ticker", "countdown", "credits", "sponsor-rotation",
                        "slide-rotation"].contains(template.behavior) {
                        TextField("Behavior value", text: $template.behaviorValue)
                    }
                    Toggle("Loop template", isOn: $template.looping)
                }

                Section("Canvas") {
                    editorCanvas
                        .listRowInsets(EdgeInsets())
                    HStack {
                        Button("Text") { addElement(type: "text") }
                        Button("Panel") { addElement(type: "panel") }
                        Button("QR") { addElement(type: "qr") }
                        Button("Image") { addElement(type: "watermark") }
                    }
                    .buttonStyle(.bordered)
                }

                Section("Layers") {
                    if template.elements.isEmpty {
                        Text("Add a layer to begin.")
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(template.elements) { element in
                            Button {
                                selectedElementID = element.id
                            } label: {
                                HStack {
                                    Image(systemName: selectedElementID == element.id
                                          ? "checkmark.circle.fill" : "circle")
                                    Text(element.text.isEmpty ? element.type.capitalized : element.text)
                                        .lineLimit(1)
                                    Spacer()
                                    Image(systemName: element.visible ? "eye" : "eye.slash")
                                }
                            }
                            .swipeActions {
                                Button(role: .destructive) {
                                    deleteElement(element.id)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                Button {
                                    moveElement(element.id, offset: 1)
                                } label: {
                                    Label("Front", systemImage: "square.3.layers.3d")
                                }
                            }
                        }
                    }
                }

                if let selectedIndex = selectedIndex {
                    Section("Selected layer") {
                        TextField("Text", text: binding(for: selectedIndex, keyPath: \.text))
                        Toggle("Visible", isOn: binding(for: selectedIndex, keyPath: \.visible))
                        Toggle("Locked", isOn: binding(for: selectedIndex, keyPath: \.locked))
                        if template.elements[selectedIndex].type == "text" {
                            valueSlider(
                                "Text size",
                                value: binding(for: selectedIndex, keyPath: \.textSize),
                                range: 8...240
                            )
                        }
                        valueSlider(
                            "Animation duration",
                            value: binding(for: selectedIndex, keyPath: \.effectTimeSeconds),
                            range: 0.1...30
                        )
                        valueSlider(
                            "Animation delay",
                            value: binding(for: selectedIndex, keyPath: \.animationDelaySeconds),
                            range: 0...30
                        )
                        valueSlider(
                            "Animation speed",
                            value: binding(for: selectedIndex, keyPath: \.animationSpeed),
                            range: 0.1...4
                        )
                        Picker(
                            "Repeat",
                            selection: binding(for: selectedIndex, keyPath: \.animationRepeatCount)
                        ) {
                            Text("Forever").tag(-1)
                            ForEach(1...20, id: \.self) { Text("\($0)").tag($0) }
                        }
                        Picker(
                            "Direction",
                            selection: binding(for: selectedIndex, keyPath: \.animationDirection)
                        ) {
                            ForEach(["auto", "left", "right", "top", "bottom"], id: \.self) {
                                Text($0.capitalized).tag($0)
                            }
                        }
                        Picker(
                            "Easing",
                            selection: binding(for: selectedIndex, keyPath: \.animationEasing)
                        ) {
                            ForEach(["linear", "ease-in", "ease-out", "ease-in-out", "bounce"], id: \.self) {
                                Text($0).tag($0)
                            }
                        }
                        ColorPicker(
                            "Color",
                            selection: Binding(
                                get: { Color(argb: template.elements[selectedIndex].colorHex) },
                                set: { template.elements[selectedIndex].colorHex = $0.argb }
                            )
                        )
                        Picker("Enter", selection: binding(for: selectedIndex, keyPath: \.animateIn)) {
                            ForEach(Self.entranceAnimations, id: \.self) { Text($0).tag($0) }
                        }
                        Picker("Exit", selection: binding(for: selectedIndex, keyPath: \.animateOut)) {
                            ForEach(Self.exitAnimations, id: \.self) { Text($0).tag($0) }
                        }
                        Picker(
                            "Continuous",
                            selection: binding(for: selectedIndex, keyPath: \.continuousAnimation)
                        ) {
                            ForEach(Self.continuousAnimations, id: \.self) { Text($0).tag($0) }
                        }
                        HStack {
                            Button("Back") { moveElement(template.elements[selectedIndex].id, offset: -1) }
                                .disabled(selectedIndex == 0)
                            Button("Front") { moveElement(template.elements[selectedIndex].id, offset: 1) }
                                .disabled(selectedIndex == template.elements.count - 1)
                            Spacer()
                            Button(role: .destructive) {
                                deleteElement(template.elements[selectedIndex].id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                        if template.elements[selectedIndex].type == "watermark" {
                            imageAssetPicker
                        }
                    }
                    if let error = manager.errorMessage {
                        Section {
                            Text(error)
                                .font(.footnote)
                                .foregroundColor(.red)
                        }
                    }
                }
            }
            .navigationTitle("Edit template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if manager.saveEditedTemplate(template) {
                            dismiss()
                        }
                    }
                    .disabled(template.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private var editorCanvas: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                Color.black
                ForEach(template.elements) { element in
                    elementPreview(element, size: size)
                        .frame(
                            width: max(1, CGFloat(element.width) * size.width),
                            height: max(1, CGFloat(element.height) * size.height)
                        )
                        .position(
                            x: CGFloat(element.x + element.width / 2) * size.width,
                            y: CGFloat(element.y + element.height / 2) * size.height
                        )
                        .rotationEffect(.degrees(element.rotationDegrees))
                        .opacity(element.opacity)
                        .overlay {
                            if selectedElementID == element.id {
                                Rectangle().stroke(Color.yellow, lineWidth: 2)
                            }
                        }
                        .overlay(alignment: .bottomTrailing) {
                            if selectedElementID == element.id && !element.locked {
                                Circle()
                                    .fill(Color.yellow)
                                    .frame(width: 24, height: 24)
                                    .overlay {
                                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundColor(.black)
                                    }
                                    .offset(x: 10, y: 10)
                                    .highPriorityGesture(
                                        DragGesture(minimumDistance: 1)
                                            .onChanged { value in
                                                resize(element, by: value.translation, in: size)
                                            }
                                            .onEnded { _ in resizeOrigins[element.id] = nil }
                                    )
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { selectedElementID = element.id }
                        .gesture(
                            DragGesture(minimumDistance: 1)
                                .onChanged { value in
                                    move(element, by: value.translation, in: size)
                                }
                                .onEnded { _ in dragOrigins[element.id] = nil }
                        )
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .background(Color.black)
    }

    private var imageAssetPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Image and logo library")
                .font(.subheadline.weight(.semibold))
            if manager.imageAssets.isEmpty {
                Text("Import PNG, JPEG, or WebP images from the graphics panel.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(manager.imageAssets) { asset in
                            Button {
                                guard let selectedIndex else { return }
                                template.elements[selectedIndex].imageFile = asset.relativePath
                            } label: {
                                VStack {
                                    if let image = UIImage(contentsOfFile: asset.url.path) {
                                        Image(uiImage: image)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 74, height: 52)
                                    }
                                    Text(asset.name)
                                        .font(.caption2)
                                        .lineLimit(1)
                                }
                                .frame(width: 80)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var selectedIndex: Int? {
        guard let selectedElementID else { return nil }
        return template.elements.firstIndex(where: { $0.id == selectedElementID })
    }

    private func elementPreview(_ element: GraphicsElement, size: CGSize) -> some View {
        Group {
            if element.type == "watermark",
               let path = element.imageFile,
               let url = manager.imageURL(for: path),
               let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else if element.type == "panel" || element.type == "shape" {
                Group {
                    if element.shapeStyle == "ellipse" {
                        Ellipse().fill(Color(argb: element.colorHex))
                    } else if element.shapeStyle == "rectangle" {
                        Rectangle().fill(Color(argb: element.colorHex))
                    } else {
                        RoundedRectangle(cornerRadius: 8).fill(Color(argb: element.colorHex))
                    }
                }
                    .overlay(alignment: .leading) {
                        if !element.text.isEmpty {
                            Text(element.text).foregroundColor(.white).padding(5)
                        }
                    }
            } else if element.type == "qr" {
                Image(systemName: "qrcode")
                    .resizable()
                    .scaledToFit()
                    .padding(4)
                    .background(Color.white)
                    .foregroundColor(.black)
            } else {
                Text(element.text.isEmpty ? element.type.uppercased() : element.text)
                    .font(.system(size: max(10, size.height * CGFloat(element.textSize) / 1080),
                                  weight: element.fontBold ? .bold : .regular))
                    .lineLimit(3)
                    .minimumScaleFactor(0.3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .foregroundColor(Color(argb: element.colorHex))
        .clipped()
    }

    private func binding<Value>(
        for index: Int,
        keyPath: WritableKeyPath<GraphicsElement, Value>
    ) -> Binding<Value> {
        Binding(
            get: { template.elements[index][keyPath: keyPath] },
            set: { template.elements[index][keyPath: keyPath] = $0 }
        )
    }

    private func valueSlider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>
    ) -> some View {
        VStack(alignment: .leading) {
            Text("\(title): \(value.wrappedValue, specifier: "%.1f")")
                .font(.caption)
            Slider(value: value, in: range)
        }
    }

    private func addElement(type: String) {
        let element = GraphicsElement(
            type: type,
            x: 0.3,
            y: 0.35,
            width: 0.4,
            height: 0.2,
            text: type == "text" ? "New text" : type == "qr" ? "QR content" : ""
        )
        template.elements.append(element)
        selectedElementID = element.id
    }

    private func deleteElement(_ id: UUID) {
        template.elements.removeAll { $0.id == id }
        selectedElementID = template.elements.first?.id
    }

    private func moveElement(_ id: UUID, offset: Int) {
        guard let index = template.elements.firstIndex(where: { $0.id == id }) else { return }
        let destination = min(max(index + offset, 0), template.elements.count - 1)
        guard destination != index else { return }
        template.elements.swapAt(index, destination)
    }

    private func move(_ element: GraphicsElement, by translation: CGSize, in size: CGSize) {
        guard !element.locked, size.width > 0, size.height > 0 else { return }
        let origin = dragOrigins[element.id] ?? element
        if dragOrigins[element.id] == nil { dragOrigins[element.id] = element }
        selectedElementID = element.id
        guard let index = template.elements.firstIndex(where: { $0.id == element.id }) else { return }
        template.elements[index].x = Double(min(
            max(CGFloat(origin.x) + translation.width / size.width, 0),
            1 - CGFloat(origin.width)
        ))
        template.elements[index].y = Double(min(
            max(CGFloat(origin.y) + translation.height / size.height, 0),
            1 - CGFloat(origin.height)
        ))
    }

    private func resize(_ element: GraphicsElement, by translation: CGSize, in size: CGSize) {
        guard !element.locked, size.width > 0, size.height > 0 else { return }
        let origin = resizeOrigins[element.id] ?? element
        if resizeOrigins[element.id] == nil { resizeOrigins[element.id] = element }
        selectedElementID = element.id
        guard let index = template.elements.firstIndex(where: { $0.id == element.id }) else { return }
        template.elements[index].width = Double(min(
            max(CGFloat(origin.width) + translation.width / size.width, 0.04),
            1 - CGFloat(origin.x)
        ))
        template.elements[index].height = Double(min(
            max(CGFloat(origin.height) + translation.height / size.height, 0.04),
            1 - CGFloat(origin.y)
        ))
    }

    private static let entranceAnimations = [
        "none", "fade", "slide-left", "slide-right", "slide-top", "slide-bottom",
        "zoom-in", "wipe-reveal", "flip", "bounce", "scale-reveal", "dissolve",
        "slide", "slide-up", "rotate", "pulse", "zoom", "typewriter"
    ]
    private static let exitAnimations = [
        "none", "fade", "slide-out", "zoom-out", "shrink", "wipe-away", "dissolve",
        "slide", "slide-up", "rotate", "pulse", "zoom", "typewriter"
    ]
    private static let continuousAnimations = [
        "none", "pulsing-live", "rotating-logo", "scrolling-ticker", "animated-gradient",
        "moving-particles", "glowing-borders", "progress-bar"
    ]
}

private extension Color {
    init(argb: UInt32) {
        self.init(
            .sRGB,
            red: Double((argb >> 16) & 0xff) / 255,
            green: Double((argb >> 8) & 0xff) / 255,
            blue: Double(argb & 0xff) / 255,
            opacity: Double((argb >> 24) & 0xff) / 255
        )
    }

    var argb: UInt32 {
        let components = UIColor(self).cgColor.components ?? [1, 1, 1, 1]
        let red = UInt32((components[0] * 255).rounded())
        let green = UInt32((components.count > 1 ? components[1] : components[0]) * 255)
        let blue = UInt32((components.count > 2 ? components[2] : components[0]) * 255)
        let alpha = UInt32((components.count > 3 ? components[3] : 1) * 255)
        return (alpha << 24) | (red << 16) | (green << 8) | blue
    }
}
