package studio.invoice

import android.app.Activity
import android.content.Context
import android.security.keystore.*
import android.util.Base64
import androidx.credentials.*
import androidx.compose.runtime.*
import androidx.compose.material3.Text
import androidx.compose.ui.platform.LocalContext
import com.google.android.libraries.identity.googleid.*
import com.google.gson.JsonParser
import kotlinx.coroutines.*
import java.net.URL
import javax.net.ssl.HttpsURLConnection
import java.security.KeyStore
import java.security.MessageDigest
import javax.crypto.*
import javax.crypto.spec.GCMParameterSpec
import studio.invoice.domain.*

private class SessionKey(val c:Context) {
    val pref=c.getSharedPreferences("account",Context.MODE_PRIVATE)
    private fun key():java.security.Key{
        val store=KeyStore.getInstance("AndroidKeyStore").apply{load(null)}
        return store.getKey("InVoiceSession",null)?:KeyGenerator.getInstance("AES","AndroidKeyStore").apply{
            init(KeyGenParameterSpec.Builder("InVoiceSession",KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT).setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
        }.generateKey()
    }
    fun put(refresh:String){val cipher=Cipher.getInstance("AES/GCM/NoPadding");cipher.init(Cipher.ENCRYPT_MODE,key());pref.edit().putString("session",Base64.encodeToString(cipher.iv+cipher.doFinal(refresh.toByteArray()),Base64.NO_WRAP)).apply()}
    fun get():String?{val blob=pref.getString("session",null)?:return null;val bytes=Base64.decode(blob,Base64.NO_WRAP);val cipher=Cipher.getInstance("AES/GCM/NoPadding");cipher.init(Cipher.DECRYPT_MODE,key(),GCMParameterSpec(128,bytes.copyOfRange(0,12)));return String(cipher.doFinal(bytes.copyOfRange(12,bytes.size)))}
    fun clear(){pref.edit().clear().apply()}
}
private suspend fun auth(path:String,data:Map<String,Any>)=withContext(Dispatchers.IO){
    val u=URL(BuildConfig.SUPABASE_URL.trimEnd('/')+"/auth/v1/"+path)
    require(u.protocol=="https")
    val conn=u.openConnection() as HttpsURLConnection
    try {conn.instanceFollowRedirects=false;conn.requestMethod="POST";conn.connectTimeout=12000;conn.readTimeout=15000;conn.doOutput=true
        conn.setRequestProperty("apikey",BuildConfig.SUPABASE_PUBLISHABLE_KEY);conn.setRequestProperty("Content-Type","application/json")
        conn.outputStream.use{it.write(Vault.gson.toJson(data).toByteArray())}
        require(conn.responseCode in 200..299){"Sign-in was declined. Check the code or try again later."}
        conn.inputStream.bufferedReader().use{JsonParser.parseString(it.readText()).asJsonObject}
    }finally{conn.disconnect()}
}
@Composable fun AccountScreen(){
    val ctx=LocalContext.current;val key=remember{SessionKey(ctx)};val scope=rememberCoroutineScope()
    var email by remember{mutableStateOf("")};var otp by remember{mutableStateOf("")};var sent by remember{mutableStateOf(false)}
    var signed by remember{mutableStateOf("")};var busy by remember{mutableStateOf(false)};var note by remember{mutableStateOf("")}
    val ready=BuildConfig.SUPABASE_URL.startsWith("https://") && BuildConfig.SUPABASE_PUBLISHABLE_KEY.isNotBlank()
    fun accept(j:com.google.gson.JsonObject){val who=j.getAsJsonObject("user").get("email").asString;key.put(j.get("refresh_token").asString);signed=who;otp="";note="Signed in.";sent=false}
    fun run(block:suspend ()->Unit){if(!busy)scope.launch{busy=true;note="";try{block()}catch(e:CancellationException){throw e}catch(e:Exception){note="Sign-in could not be completed. Check your connection, account details and provider settings."}finally{busy=false}}}
    LaunchedEffect(Unit){if(ready)run{key.get()?.let{accept(auth("token?grant_type=refresh_token",mapOf("refresh_token" to it)))}}}
    Kicker("SETTINGS   /   ACCOUNT");Head(if(signed.isEmpty())"Guest workspace" else "Your account")
    Body("Invoices stay on this device. Use a JSON backup to move your ledger to another phone.")
    if(note.isNotEmpty())Text(note)
    if(!ready){Body("Online sign-in is not configured in this build. All invoice tools are available in guest mode.");return}
    if(signed.isNotEmpty()){Text(signed);Action("Sign out on this device"){key.clear();signed="";note="Signed out."};return}
    Field("Email address",email){email=it;sent=false}
    Action("Send a six-digit code",enabled=!busy && android.util.Patterns.EMAIL_ADDRESS.matcher(email.trim()).matches()){run{auth("otp",mapOf("email" to email.trim(),"create_user" to true));sent=true;note="Check your email for the code."}}
    if(sent){Field("Six-digit code",otp){otp=it.filter(Char::isDigit).take(6)};Action("Verify code",true,!busy && otp.length==6){run{accept(auth("verify",mapOf("type" to "email","email" to email.trim(),"token" to otp)))}}}
    if(BuildConfig.GOOGLE_WEB_CLIENT_ID.isNotBlank())Action("Continue with Google",enabled=!busy){run{
        val nonce=uid()+uid();val digest=MessageDigest.getInstance("SHA-256").digest(nonce.toByteArray()).joinToString(""){"%02x".format(it)}
        val option=GetSignInWithGoogleOption.Builder(BuildConfig.GOOGLE_WEB_CLIENT_ID).setNonce(digest).build()
        val credential=CredentialManager.create(ctx).getCredential(ctx as Activity,GetCredentialRequest.Builder().addCredentialOption(option).build()).credential
        val id=GoogleIdTokenCredential.createFrom(credential.data).idToken
        accept(auth("token?grant_type=id_token",mapOf("provider" to "google","id_token" to id,"nonce" to nonce)))
    }}
}
