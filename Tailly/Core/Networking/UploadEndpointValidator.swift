import Foundation

enum UploadEndpointValidator {
    static func validate(_ rawValue: String) throws -> URL {
        guard let url = URL(string: rawValue),
              url.scheme?.lowercased() == "https",
              url.host?.lowercased() == AppConfiguration.uploadHost.lowercased(),
              url.user == nil,
              url.password == nil,
              url.port == nil || url.port == 443 else {
            throw GraphQLError(message: "Сервер вернул недопустимый адрес загрузки.")
        }
        return url
    }
}
