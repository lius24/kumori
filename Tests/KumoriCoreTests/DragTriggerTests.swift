import Testing
@testable import KumoriCore

@Test func ignoresStalePasteboard() { var t = DragTrigger(); t.mouseDown(changeCount: 5, shift: false)
  do { let r = t.dragged(changeCount: 5, hasFileURLs: true, shift: true); #expect(!r) } }
@Test func needsShift() { var t = DragTrigger(); t.mouseDown(changeCount: 5, shift: false)
  do { let r = t.dragged(changeCount: 6, hasFileURLs: true, shift: false); #expect(!r) }
  do { let r = t.dragged(changeCount: 6, hasFileURLs: true, shift: true); #expect(r) }
  do { let r = t.dragged(changeCount: 6, hasFileURLs: true, shift: true); #expect(!r) } }   // 同一次拖拽只触发一次
@Test func shiftHeldBeforeDragDoesNotCount() { var t = DragTrigger(); t.mouseDown(changeCount: 5, shift: true)
  do { let r = t.dragged(changeCount: 6, hasFileURLs: true, shift: true); #expect(!r) }     // Shift 多选后直接拖走
  do { let r = t.dragged(changeCount: 6, hasFileURLs: true, shift: false); #expect(!r) }    // 拖动中松开
  do { let r = t.dragged(changeCount: 6, hasFileURLs: true, shift: true); #expect(r) } }    // 再按下 → 弹
@Test func needsFiles() { var t = DragTrigger(); t.mouseDown(changeCount: 5, shift: false)
  do { let r = t.dragged(changeCount: 6, hasFileURLs: false, shift: true); #expect(!r) } }
@Test func resetsOnMouseUp() { var t = DragTrigger(); t.mouseDown(changeCount: 5, shift: false)
  _ = t.dragged(changeCount: 6, hasFileURLs: true, shift: true); t.mouseUp(); t.mouseDown(changeCount: 6, shift: false)
  do { let r = t.dragged(changeCount: 6, hasFileURLs: true, shift: true); #expect(!r) } }
