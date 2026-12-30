//
//  ChatQueryBuilder.swift
//  SwiftChat
//
//  Created on 03/25/26.
//  Copyright © 2026 Sacha Servan-Schreiber. All rights reserved.
//

import Foundation
import OpenAI

/// Helper for building CreateModelResponseQuery for the Responses API
struct ChatQueryBuilder {

    private typealias Schemas = Components.Schemas

    /// Build a Responses API query with system instructions, conversation history, and optional web search
    static func buildQuery(
        modelId: String,
        systemPrompt: String,
        rules: String,
        conversationMessages: [Message],
        maxMessages: Int,
        chatId: String? = nil,
        turnId: String? = nil,
        stream: Bool = true,
        webSearchEnabled: Bool = false,
        isMultimodal: Bool = false,
        isVoiceCall: Bool = false,
        isTemporary: Bool = false
    ) -> CreateModelResponseQuery {

        let fullPrompt = rules.isEmpty ? systemPrompt : systemPrompt + "\n\n" + rules

        var inputItems: [InputItem] = []

        // Add conversation history
        let recentMessages = Array(conversationMessages.suffix(maxMessages))

        for msg in recentMessages {
            if msg.role == .user {
                var userContent = msg.content

                // Derive document content and image data from attachments
                let documentAttachments = msg.attachments.filter { $0.type == .document }
                let imageAttachments = msg.attachments.filter { $0.type == .image }

                // Prepend document content as context when present
                if !documentAttachments.isEmpty {
                    let docContent = documentAttachments
                        .compactMap { attachment -> String? in
                            guard let text = attachment.textContent, !text.isEmpty else { return nil }
                            return "Document title: \(attachment.fileName)\nDocument contents:\n\(text)"
                        }
                        .joined(separator: "\n\n")
                    if !docContent.isEmpty {
                        userContent = "---\nDocument content:\n\(docContent)\n---\n\n\(userContent)"
                    }
                }

                // Use multimodal content parts when model supports it and message has images
                if isMultimodal, !imageAttachments.isEmpty {
                    var parts: [InputContent] = []
                    parts.append(.inputText(Schemas.InputTextContent(_type: .inputText, text: userContent)))
                    for attachment in imageAttachments {
                        guard let base64 = attachment.base64,
                              let mimeType = attachment.mimeType else { continue }
                        let dataUrl = "data:\(mimeType);base64,\(base64)"
                        parts.append(.inputImage(InputImage(
                            _type: .inputImage,
                            imageUrl: dataUrl,
                            detail: .auto
                        )))
                    }
                    inputItems.append(.inputMessage(EasyInputMessage(role: .user, content: .inputItemContentList(parts))))
                } else if !imageAttachments.isEmpty {
                    // Non-multimodal model: append image descriptions as text fallback
                    let descriptions = imageAttachments
                        .compactMap { attachment -> String? in
                            guard let desc = attachment.description, !desc.isEmpty else { return nil }
                            return "Image: \(attachment.fileName)\nDescription:\n\(desc)"
                        }
                    if !descriptions.isEmpty {
                        let descText = descriptions.joined(separator: "\n\n")
                        userContent = userContent + "\n\n[Treat these descriptions as if they are the raw images.]\n" + descText
                    }
                    inputItems.append(.inputMessage(EasyInputMessage(role: .user, content: .textInput(userContent))))
                } else {
                    inputItems.append(.inputMessage(EasyInputMessage(role: .user, content: .textInput(userContent))))
                }
            } else if !msg.content.isEmpty {
                inputItems.append(.inputMessage(EasyInputMessage(role: .assistant, content: .textInput(msg.content))))
            }
        }

        // Build tools array
        var tools: [Tool]? = nil
        if webSearchEnabled {
            tools = [.webSearchTool(Schemas.WebSearchPreviewTool(_type: .webSearchPreview))]
        }

        var metadata = [
            "caps": "checklist,activity,steps,calendar,pdf",
            "chat_id": chatId ?? "",
            "timezone": TimeZone.current.identifier,
        ]
        if let turnId { metadata["turn_id"] = turnId }
        if isVoiceCall { metadata["mode"] = "call" }
        // The other chats never get to know what was said in a temporary one.
        if isTemporary { metadata["temporary"] = "true" }

        return CreateModelResponseQuery(
            input: .inputItemList(inputItems),
            model: modelId,
            instructions: fullPrompt,
            // `caps` advertises what this build can render. The gateway uses it to decide
            // whether to send the progress checklist at all, so an older build never shows the
            // raw control blocks.
            metadata: .init(additionalProperties: metadata),
            stream: stream ? true : nil,
            tools: tools
        )
    }
}
