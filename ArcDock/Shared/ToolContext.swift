struct ToolContext {
    let close: () -> Void
    let setToolUIVisible: (Bool) -> Void
    let setToolPreviewVisible: (Bool) -> Void
}
