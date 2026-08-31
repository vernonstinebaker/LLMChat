import LLMChatKit
import SwiftUI

// MARK: - Attachment Composer UI

#if os(macOS)
    import AppKit

    extension MessageAttachment {
        var platformImage: NSImage? {
            NSImage(data: data)
        }
    }
#else
    import UIKit

    extension MessageAttachment {
        var platformImage: UIImage? {
            UIImage(data: data)
        }
    }
#endif

/// Thumbnail chips for images pending attachment in the composer.
struct PendingAttachmentStrip: View {
    @Binding var attachments: [MessageAttachment]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(attachments) { attachment in
                    PendingAttachmentChip(attachment: attachment) {
                        attachments.removeAll { $0.id == attachment.id }
                    }
                }
            }
        }
        .frame(height: 64)
        .accessibilityIdentifier("chat.pendingAttachments")
    }
}

private struct PendingAttachmentChip: View {
    let attachment: MessageAttachment
    let onRemove: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if let image = attachment.platformImage {
                    #if os(macOS)
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFill()
                    #else
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    #endif
                } else {
                    Rectangle()
                        .fill(.quaternary)
                        .overlay {
                            Image(systemName: "photo")
                                .foregroundStyle(.secondary)
                        }
                }
            }
            .frame(width: 64, height: 56)
            .clipShape(.rect(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(.separator, lineWidth: 0.5)
            )

            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.white, .black.opacity(0.6))
            }
            .buttonStyle(.plain)
            .offset(x: 4, y: -4)
            .accessibilityIdentifier("chat.removeAttachment")
        }
    }
}
