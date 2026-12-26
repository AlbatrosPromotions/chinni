import Foundation

/// Everything read off the disk about who made what, before anybody draws a conclusion from it.
/// Reading and judging are apart so that a judgement can be repeated on the same facts, here or for another Mac.
public struct OriginFacts: Codable, Sendable {
    public var home = "", system = "", at = Date.now
    public var programs: [Program] = []
    public var units: [Unit] = []
    /// Names of the parts of macOS itself, and the tools the person runs in the terminal with the places they really lie in.
    public var ofSystem: Set<String> = [], tools: [String: String] = [:]
    /// Names in the terminal that lead to a program that is gone, with the place they led to.
    public var lostTools: [String: String] = [:]
    /// Inner names of apps that macOS knows of outside the folders for apps, with their places.
    public var elsewhere: [String: String] = [:]

    /// Something that writes files: an app that is here, or one that is only known by its traces.
    public struct Program: Codable, Sendable {
        /// The inner name in small letters.
        public var id: String
        public var name: String
        /// nil when it is not on this Mac any more.
        public var path: String?
        public var team: String?
        /// Its own inner name and those of all its parts.
        public var ids: Set<String> = []
        /// Containers it shares, as its signature says.
        public var groups: Set<String> = []
        /// Places it names itself, from the home folder on: by the rules of the kit it is built with, or in its signature.
        public var declared: Set<String> = []
        public var names: Set<String> = []
        /// Places its code speaks of, among those that are there.
        public var spoken: Set<String> = []
        /// Names of units that stand in its code as a word of their own.
        public var words: Set<String> = []
        /// Names of the processes it runs as.
        public var runs: Set<String> = []
        public var used: [Date] = []
        public var added: Date?
        public var isSandboxed = false
        /// Packages that put it here.
        public var packages: Set<String> = []
    }

    /// One file or folder that belongs to somebody as a whole, unless its parts say otherwise.
    public struct Unit: Codable, Sendable {
        public var path: String
        public var isFolder = false
        public var born: Date?, changed: Date?
        /// How many files were looked at, and the marks macOS left on them.
        public var looked = 0
        public var marks: [String: Int] = [:]
        public var agents: [String: Int] = [:]
        /// Days on which something in it was changed, counted from 1970.
        public var days: Set<Int> = []
        /// Minutes, counted from 1970, in which something in it came to be or was changed: when its owner was at work.
        public var births: Set<Int> = [], changes: Set<Int> = []
        /// Apps its small files name by a place where nothing is any more.
        public var gone: Set<String> = []
        /// Who signed the programs that lie in it: "team" and "team/inner name".
        public var signers: Set<String> = []
        /// Apps named by their place, and inner names, inside its small files.
        public var speaksOf: Set<String> = []
        /// Programs that have something in it open now.
        public var openBy: Set<String> = []
        /// Packages that put it here, and who may command the helper that it is.
        public var packages: Set<String> = [], masters: Set<String> = []
        /// What a link or a launch entry leads to.
        public var leadsTo: Set<String> = []
        /// Those of them that are not there any more.
        public var lost: Set<String> = []
        public var parts: [Unit] = []

        public var name: String { (path as NSString).lastPathComponent }
    }
}
