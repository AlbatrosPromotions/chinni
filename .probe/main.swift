// Vaqtincha: macOS yashirin nusxani ochganda uning asl joyi topilishini sinaydi.
import Foundation
typealias Make = @convention(c) (CFURL, CFURL?, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<CFURL>?
let lib = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY)
guard let f = dlsym(lib, "SecTranslocateCreateSecureDirectoryForURL") else { print("no function"); exit(1) }
let app = URL(filePath: CommandLine.arguments[1]); var error: Unmanaged<CFError>?
guard let made = unsafeBitCast(f, to: Make.self)(app as CFURL, nil, &error)?.takeRetainedValue() as URL? else { print("failed \(String(describing: error?.takeRetainedValue()))"); exit(1) }
print("hidden \(made.path)"); print("temporary \(InstallWindow.isTemporary(made)) origin \(InstallWindow.origin(of: made).path) image \(InstallWindow.isOnImage(InstallWindow.origin(of: made)))")
