import AppKit

struct StatusIconRenderer {
    /// Lazy image: AppKit redraws it per appearance, so the dynamic colours follow light/dark and a tinted menu bar.
    func render(provider: PopoverProvider, primaryPercent: Int?, secondaryPercent: Int?, refreshState: RefreshState, isWeeklyExhausted: Bool) -> NSImage {
        NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let effectivePrimaryPercent = isWeeklyExhausted ? 100 : primaryPercent
            let level: UsageLevel = isWeeklyExhausted ? .critical : UsageLevelResolver.resolve(for: effectivePrimaryPercent)
            let strokeColor = color(for: level)
            let primaryRect = NSRect(x: 2, y: 2, width: 12, height: 14)
            let path = NSBezierPath(roundedRect: primaryRect, xRadius: 3, yRadius: 3)

            strokeColor.setStroke()
            path.lineWidth = 1.5
            path.stroke()

            NSGraphicsContext.saveGraphicsState()
            if let effectivePrimaryPercent {
                let fillHeight = max(0, min(1, CGFloat(effectivePrimaryPercent) / 100.0)) * (primaryRect.height - 3)
                let fillRect = NSRect(
                    x: primaryRect.minX + 1.5,
                    y: primaryRect.minY + 1.5,
                    width: primaryRect.width - 3,
                    height: fillHeight
                )
                let clipped = NSBezierPath(roundedRect: primaryRect.insetBy(dx: 1.5, dy: 1.5), xRadius: 2, yRadius: 2)
                clipped.addClip()
                color(for: level).withAlphaComponent(refreshAlpha(for: refreshState)).setFill()
                fillRect.fill()
            } else {
                NSColor.tertiaryLabelColor.setStroke()
                let slash = NSBezierPath()
                slash.move(to: CGPoint(x: 4, y: 4))
                slash.line(to: CGPoint(x: 12, y: 12))
                slash.lineWidth = 1.2
                slash.stroke()
            }
            NSGraphicsContext.restoreGraphicsState()

            drawSecondaryBadge(
                provider: provider,
                percent: secondaryPercent,
                refreshState: refreshState,
                level: isWeeklyExhausted ? .critical : UsageLevelResolver.resolve(for: secondaryPercent),
                isWeeklyExhausted: isWeeklyExhausted
            )

            if case .refreshing = refreshState {
                NSColor.white.withAlphaComponent(0.4).setFill()
                NSBezierPath(ovalIn: NSRect(x: 7, y: 7, width: 4, height: 4)).fill()
            }
            return true
        }
    }

    private func drawSecondaryBadge(provider: PopoverProvider, percent: Int?, refreshState: RefreshState, level: UsageLevel, isWeeklyExhausted: Bool) {
        let badgeRect = NSRect(x: 10.0, y: 9.0, width: 7, height: 7)
        let badge = NSBezierPath(roundedRect: badgeRect, xRadius: 2.2, yRadius: 2.2)
        let badgeColor = color(for: level).withAlphaComponent(refreshAlpha(for: refreshState))

        NSColor.windowBackgroundColor.setFill()
        badge.fill()

        badgeColor.setFill()
        badge.fill()

        if isWeeklyExhausted {
            NSColor.white.withAlphaComponent(0.95).setStroke()
            drawExhaustedGlyph(in: badgeRect)
        } else {
            // The unavailable badge is a pale grey in dark menu bars, so its glyph takes the opposite tone.
            (percent == nil ? NSColor.windowBackgroundColor : NSColor.white.withAlphaComponent(0.95)).setStroke()
            switch provider {
            case .codex: drawCodexGlyph(in: badgeRect)
            case .claude: drawClaudeGlyph(in: badgeRect)
            case .antigravity: drawAntigravityGlyph(in: badgeRect)
            }
        }
    }

    private func drawCodexGlyph(in rect: NSRect) {
        let insetRect = rect.insetBy(dx: 1.1, dy: 1.35)
        let centerX = insetRect.midX
        let midY = insetRect.midY

        let left = NSBezierPath()
        left.move(to: CGPoint(x: centerX - 1.6, y: insetRect.maxY))
        left.line(to: CGPoint(x: insetRect.minX, y: midY))
        left.line(to: CGPoint(x: centerX - 1.6, y: insetRect.minY))
        left.lineWidth = 1.05
        left.lineCapStyle = .round
        left.lineJoinStyle = .round
        left.stroke()

        let right = NSBezierPath()
        right.move(to: CGPoint(x: centerX + 1.6, y: insetRect.maxY))
        right.line(to: CGPoint(x: insetRect.maxX, y: midY))
        right.line(to: CGPoint(x: centerX + 1.6, y: insetRect.minY))
        right.lineWidth = 1.05
        right.lineCapStyle = .round
        right.lineJoinStyle = .round
        right.stroke()

        let bar = NSBezierPath()
        bar.move(to: CGPoint(x: centerX, y: insetRect.minY + 0.3))
        bar.line(to: CGPoint(x: centerX, y: insetRect.maxY - 0.3))
        bar.lineWidth = 0.9
        bar.lineCapStyle = .round
        bar.stroke()
    }

    /// A three-stroke asterisk, echoing Claude's spark.
    private func drawClaudeGlyph(in rect: NSRect) {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let path = NSBezierPath()
        for angle in stride(from: 0.0, to: Double.pi, by: Double.pi / 3) {
            let dx = CGFloat(cos(angle + .pi / 2)) * 2.1, dy = CGFloat(sin(angle + .pi / 2)) * 2.1
            path.move(to: CGPoint(x: center.x - dx, y: center.y - dy))
            path.line(to: CGPoint(x: center.x + dx, y: center.y + dy))
        }
        path.lineWidth = 0.95
        path.lineCapStyle = .round
        path.stroke()
    }

    /// An upward chevron, for Antigravity.
    private func drawAntigravityGlyph(in rect: NSRect) {
        let path = NSBezierPath()
        path.move(to: CGPoint(x: rect.midX - 2, y: rect.midY - 1.1))
        path.line(to: CGPoint(x: rect.midX, y: rect.midY + 1.5))
        path.line(to: CGPoint(x: rect.midX + 2, y: rect.midY - 1.1))
        path.lineWidth = 1.1
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }

    private func drawExhaustedGlyph(in rect: NSRect) {
        let line = NSBezierPath()
        line.move(to: CGPoint(x: rect.minX + 1.6, y: rect.midY))
        line.line(to: CGPoint(x: rect.maxX - 1.6, y: rect.midY))
        line.lineWidth = 1.2
        line.lineCapStyle = .round
        line.stroke()
    }

    private func color(for level: UsageLevel) -> NSColor {
        switch level {
        case .normal:
            return NSColor.systemGreen
        case .warning:
            return NSColor.systemOrange
        case .critical:
            return NSColor.systemRed
        case .unavailable:
            return NSColor.tertiaryLabelColor
        }
    }

    private func refreshAlpha(for refreshState: RefreshState) -> CGFloat {
        switch refreshState {
        case .refreshing:
            return 0.6
        case .idle, .failed:
            return 0.95
        }
    }
}
