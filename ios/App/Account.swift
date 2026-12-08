import SwiftUI
import AuthenticationServices
import CryptoKit
import Security

private enum AuthFault:Error{case invalid}
private enum Keychain {
    static var query:[String:Any]{[kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:(Bundle.main.bundleIdentifier ?? "InVoice")+".session",kSecAttrAccount as String:"refresh"]}
    static func load()->String?{var q=query;q[kSecReturnData as String]=true;var result:CFTypeRef?;guard SecItemCopyMatching(q as CFDictionary,&result)==errSecSuccess,let d=result as? Data else{return nil};return String(data:d,encoding:.utf8)}
    static func put(_ s:String)throws{let d=Data(s.utf8);var q=query;q[kSecValueData as String]=d;q[kSecAttrAccessible as String]=kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status=SecItemAdd(q as CFDictionary,nil);if status==errSecDuplicateItem{guard SecItemUpdate(query as CFDictionary,[kSecValueData as String:d] as CFDictionary)==errSecSuccess else{throw AuthFault.invalid}}else if status != errSecSuccess{throw AuthFault.invalid}}
    static func clear(){SecItemDelete(query as CFDictionary)}
}
@MainActor final class AccountModel:NSObject,ObservableObject,ASWebAuthenticationPresentationContextProviding {
    @Published var email="";@Published var code="";@Published var signed="";@Published var note="";@Published var sent=false;@Published var busy=false
    private var session:ASWebAuthenticationSession?
    private let host=Bundle.main.object(forInfoDictionaryKey:"SupabaseHost") as? String ?? ""
    private let key=Bundle.main.object(forInfoDictionaryKey:"SupabaseKey") as? String ?? ""
    var ready:Bool { !host.isEmpty && !key.isEmpty }
    func presentationAnchor(for session:ASWebAuthenticationSession)->ASPresentationAnchor{
        UIApplication.shared.connectedScenes.compactMap{$0 as? UIWindowScene}.flatMap(\.windows).first(where:\.isKeyWindow) ?? ASPresentationAnchor()
    }
    private func post(_ path:String,_ body:[String:Any])async throws -> [String:Any] {
        guard ready,let url=URL(string:"https://"+host+"/auth/v1/"+path),url.host==host else{throw AuthFault.invalid}
        var request=URLRequest(url:url,timeoutInterval:18);request.httpMethod="POST";request.setValue(key,forHTTPHeaderField:"apikey");request.setValue("application/json",forHTTPHeaderField:"Content-Type");request.httpBody=try JSONSerialization.data(withJSONObject:body)
        let (data,res)=try await URLSession.shared.data(for:request)
        guard let http=res as? HTTPURLResponse,(200..<300).contains(http.statusCode),let json=try JSONSerialization.jsonObject(with:data) as? [String:Any] else{throw AuthFault.invalid};return json
    }
    private func accept(_ json:[String:Any])throws{guard let refresh=json["refresh_token"] as? String,let user=json["user"] as? [String:Any],let address=user["email"] as? String else{throw AuthFault.invalid};try Keychain.put(refresh);signed=address;sent=false;code="";note="Signed in."}
    private func run(_ work:@escaping ()async throws->Void){guard !busy else{return};busy=true;note="";Task{defer{busy=false};do{try await work()}catch{note="Sign-in could not be completed. Check your connection, code and provider settings."}}}
    func resume(){guard ready,let r=Keychain.load() else{return};run{try await self.accept(self.post("token?grant_type=refresh_token",["refresh_token":r]))}}
    func requestCode(){run{_ = try await self.post("otp",["email":self.email.trimmingCharacters(in:.whitespaces),"create_user":true]);self.sent=true;self.note="Check your email for the code."}}
    func verify(){run{try await self.accept(self.post("verify",["type":"email","email":self.email.trimmingCharacters(in:.whitespaces),"token":self.code]))}}
    func logout(){Keychain.clear();signed="";note="Signed out on this device."}
    func google(){
        guard !busy,let scheme=Bundle.main.bundleIdentifier else{return}
        let verifier=UUID().uuidString+UUID().uuidString
        let challenge=Data(SHA256.hash(data:Data(verifier.utf8))).base64EncodedString().replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"=",with:"")
        var parts=URLComponents();parts.scheme="https";parts.host=host;parts.path="/auth/v1/authorize"
        parts.queryItems=[URLQueryItem(name:"provider",value:"google"),URLQueryItem(name:"redirect_to",value:scheme+"://auth"),URLQueryItem(name:"code_challenge",value:challenge),URLQueryItem(name:"code_challenge_method",value:"s256")]
        guard let url=parts.url else{return};busy=true
        let auth=ASWebAuthenticationSession(url:url,callbackURLScheme:scheme){[weak self] result,_ in Task{@MainActor in
            guard let self else{return};self.session=nil;self.busy=false
            guard let result,result.host=="auth",let c=URLComponents(url:result,resolvingAgainstBaseURL:false)?.queryItems?.first(where:{$0.name=="code"})?.value else{self.note="Google sign-in was closed.";return}
            self.run{try await self.accept(self.post("token?grant_type=pkce",["auth_code":c,"code_verifier":verifier]))}
        }}
        session=auth;auth.presentationContextProvider=self;if !auth.start(){session=nil;busy=false;note="Could not open Google sign-in."}
    }
}
struct AccountView:View{
    @StateObject private var account=AccountModel()
    var body:some View{VStack(alignment:.leading,spacing:14){
        Kicker("SETTINGS   /   ACCOUNT");TitleText(account.signed.isEmpty ? "Guest workspace":"Your account")
        Text("Invoices stay on this device. Use a JSON backup to move your ledger to another phone.")
        if !account.ready{Text("Online sign-in is not configured in this build. All invoice tools are available in guest mode.")}
        else if !account.signed.isEmpty{Text(account.signed);Control("Sign out on this device"){account.logout()}}
        else {
            Entry("Email address",$account.email).textInputAutocapitalization(.never).keyboardType(.emailAddress).onChange(of:account.email){_,_ in account.sent=false}
            Control("Send a six-digit code"){account.requestCode()}.disabled(account.busy || !account.email.contains("@"))
            if account.sent{Entry("Six-digit code",$account.code).keyboardType(.numberPad).textContentType(.oneTimeCode);Control("Verify code",true){account.verify()}.disabled(account.busy || account.code.count != 6)}
            Control("Continue with Google"){account.google()}.disabled(account.busy)
        }
        if !account.note.isEmpty{Text(account.note)}
    }.onAppear{account.resume()}}
}
