import Foundation

nonisolated enum HTTPMethod: String, Sendable {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case patch = "PATCH"
    case delete = "DELETE"
}

nonisolated struct RequestBody: Sendable {
    let contentType: String
    let data: Data

    static func json(_ value: some Encodable) throws -> RequestBody {
        RequestBody(contentType: "application/json", data: try JSONEncoder().encode(value))
    }

    static func text(_ value: String) -> RequestBody {
        RequestBody(contentType: "text/plain; charset=utf-8", data: Data(value.utf8))
    }

    static func multipart(_ fields: [MultipartField], boundary: String = "Boundary-\(UUID().uuidString)") -> RequestBody {
        var body = Data()

        for field in fields {
            var disposition = "form-data; name=\"\(field.name.quotedParameter)\""
            if let fileName = field.fileName {
                disposition += "; filename=\"\(fileName.quotedParameter)\""
            }

            body.append(Data("--\(boundary)\r\n".utf8))
            body.append(Data("Content-Disposition: \(disposition)\r\n".utf8))
            body.append(Data("Content-Type: \(field.mimeType)\r\n\r\n".utf8))
            body.append(field.data)
            body.append(Data("\r\n".utf8))
        }

        body.append(Data("--\(boundary)--\r\n".utf8))
        return RequestBody(contentType: "multipart/form-data; boundary=\(boundary)", data: body)
    }
}

nonisolated struct MultipartField: Sendable {
    let name: String
    let data: Data
    var fileName: String?
    var mimeType = "text/plain"
}

private extension String {
    /// File names come from the user's documents, so a quote or line break must not end the header early.
    nonisolated var quotedParameter: String {
        replacingOccurrences(of: "\"", with: "%22")
            .replacingOccurrences(of: "\r", with: "%0D")
            .replacingOccurrences(of: "\n", with: "%0A")
    }
}
