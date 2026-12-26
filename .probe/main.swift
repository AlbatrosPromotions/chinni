// Vaqtincha: yashirin nusxaning asl joyi topilishini sinaydi.
import Foundation
let app = URL(filePath: CommandLine.arguments[1]), from = InstallWindow.origin(of: app)
print("temporary \(InstallWindow.isTemporary(app)) origin \(from.path) image \(InstallWindow.isOnImage(from))")
