import AppIntents
import WidgetKit
struct TogglePayment: AppIntent {
    static var title:LocalizedStringResource = "Toggle invoice payment"
    static var authenticationPolicy:IntentAuthenticationPolicy = .requiresAuthentication
    @Parameter(title:"Invoice ID") var invoiceID:String
    init(){}
    init(_ id:String){invoiceID=id}
    func perform()async throws->some IntentResult{
        try Disk.edit{book in guard let n=book.invoices.firstIndex(where:{$0.id==invoiceID}) else{return};book.invoices[n].paid.toggle()}
        WidgetCenter.shared.reloadAllTimelines();return .result()
    }
}
