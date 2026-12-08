import Foundation
enum Disk {
    static func url() throws -> URL {
        guard let group=Bundle.main.object(forInfoDictionaryKey:"InVoiceGroup") as? String,
              let root=FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:group) else {throw Fault.storage}
        return root.appendingPathComponent("field-book.json")
    }
    static func read(_ location: URL) throws -> Book {
        guard FileManager.default.fileExists(atPath:location.path) else {return Book()}
        return try Book.decode(Data(contentsOf:location))
    }
    static func load() throws -> Book {
        let u=try url();var error:NSError?;var value:Result<Book,Error> = .failure(Fault.storage)
        NSFileCoordinator().coordinate(readingItemAt:u,options:[],error:&error){location in value=Result{try read(location)}}
        if let error {throw error}; return try value.get()
    }
    @discardableResult static func edit(recover:Bool=false,_ change:(inout Book)throws->Void)throws -> Book {
        let u=try url();var error:NSError?;var value:Result<Book,Error> = .failure(Fault.storage)
        NSFileCoordinator().coordinate(writingItemAt:u,options:.forReplacing,error:&error){location in
            value=Result{
                var b:Book
                do {b=try read(location)} catch {guard recover else {throw error};b=Book()}
                try change(&b);try b.data().write(to:location,options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication]);return b
            }
        }
        if let error {throw error};return try value.get()
    }
}
