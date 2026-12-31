import SwiftUI

struct ProgramLayoutEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var pipeline: ProgramCompositionPipeline
    @State private var frames: [CGRect]
    @State private var selectedIndex: Int
    @State private var dragOrigin: CGRect?
    @State private var resizeOrigin: CGRect?

    init(pipeline: ProgramCompositionPipeline) {
        self.pipeline = pipeline
        _frames = State(initialValue: pipeline.customLayoutFrames)
        _selectedIndex = State(initialValue: pipeline.customLayoutInputIndex)
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 16) {
                editorCanvas
                    .padding(.horizontal)
                Picker("Selected layout pane", selection: $selectedIndex) {
                    ForEach(frames.indices, id: \.self) { index in
                        Text("Pane \(index + 1)").tag(index)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                Text("Live inputs fill panes in order: local camera first, then connected remote cameras. Unavailable inputs leave their pane black.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .padding(.horizontal)
                Spacer(minLength: 0)
            }
            .padding(.top)
            .navigationTitle("Custom layout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        pipeline.setCustomLayoutFrames(frames)
                        pipeline.setCustomLayoutInputIndex(selectedIndex)
                        pipeline.setLayout(.custom)
                        dismiss()
                    }
                }
            }
        }
    }

    private var editorCanvas: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                Color.black
                ForEach(frames.indices, id: \.self) { index in
                    let frame = frames[index]
                    Rectangle()
                        .fill(index == selectedIndex
                              ? Color.blue.opacity(0.58)
                              : Color.gray.opacity(0.35))
                        .overlay {
                            Rectangle()
                                .stroke(index == selectedIndex ? .yellow : .white.opacity(0.75),
                                        lineWidth: index == selectedIndex ? 3 : 1)
                        }
                        .overlay {
                            Text("CAM \(index + 1)")
                                .font(.headline)
                                .foregroundColor(.white)
                        }
                        .frame(width: frame.width * size.width,
                               height: frame.height * size.height)
                        .position(x: (frame.minX + frame.width / 2) * size.width,
                                  y: (frame.minY + frame.height / 2) * size.height)
                        .overlay(alignment: .bottomTrailing) {
                            if index == selectedIndex {
                                Circle()
                                    .fill(.yellow)
                                    .frame(width: 26, height: 26)
                                    .offset(x: 10, y: 10)
                                    .highPriorityGesture(
                                        DragGesture(minimumDistance: 1)
                                            .onChanged { value in
                                                resize(by: value.translation, in: size)
                                            }
                                            .onEnded { _ in resizeOrigin = nil }
                                    )
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { selectedIndex = index }
                        .gesture(
                            DragGesture(minimumDistance: 1)
                                .onChanged { value in
                                    selectedIndex = index
                                    move(by: value.translation, in: size)
                                }
                                .onEnded { _ in dragOrigin = nil }
                        )
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .background(Color.black)
    }

    private func move(by translation: CGSize, in size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        if dragOrigin == nil { dragOrigin = frames[selectedIndex] }
        guard let origin = dragOrigin else { return }
        let x = min(max(origin.minX + translation.width / size.width, 0), 1 - origin.width)
        let y = min(max(origin.minY + translation.height / size.height, 0), 1 - origin.height)
        frames[selectedIndex] = CGRect(x: x, y: y, width: origin.width, height: origin.height)
    }

    private func resize(by translation: CGSize, in size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        if resizeOrigin == nil { resizeOrigin = frames[selectedIndex] }
        guard let origin = resizeOrigin else { return }
        let width = min(max(origin.width + translation.width / size.width, 0.12), 1 - origin.minX)
        let height = min(max(origin.height + translation.height / size.height, 0.12), 1 - origin.minY)
        frames[selectedIndex] = CGRect(x: origin.minX, y: origin.minY,
                                       width: width, height: height)
    }
}
