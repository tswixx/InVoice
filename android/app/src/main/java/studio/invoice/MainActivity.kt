package studio.invoice

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.widget.VideoView
import android.net.Uri
import androidx.activity.ComponentActivity
import androidx.activity.compose.*
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.*
import androidx.compose.ui.unit.*
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import kotlinx.coroutines.launch
import java.time.LocalDate
import studio.invoice.domain.*

class MainActivity:ComponentActivity(){
    private var route by mutableStateOf("")
    private var counter by mutableIntStateOf(0)
    override fun onCreate(savedInstanceState:Bundle?){super.onCreate(savedInstanceState);route=intent.getStringExtra("screen").orEmpty();setContent { Workspace(route,counter) }}
    override fun onNewIntent(intent:Intent){super.onNewIntent(intent);setIntent(intent);route=intent.getStringExtra("screen").orEmpty();counter++}
}
@Composable fun Workspace(route:String,counter:Int){
    val ctx=LocalContext.current
    val disk=remember{Disk(ctx)}
    val initial=remember{runCatching{disk.load()}}
    var book by remember{mutableStateOf(initial.getOrDefault(Book()))}
    var blocked by remember{mutableStateOf(initial.isFailure)}
    var screen by rememberSaveable{mutableStateOf("home")}
    var message by remember{mutableStateOf(if(blocked)"Ledger could not be read. Restore a backup to continue." else "")}
    var text by rememberSaveable{mutableStateOf("")}
    var draft by rememberSaveable{mutableStateOf("")}
    var adding by rememberSaveable{mutableStateOf(false)}
    var unpaid by rememberSaveable{mutableStateOf(false)}
    var recording by remember{mutableStateOf(false)}
    var pending by remember{mutableStateOf(false)}
    var level by remember{mutableFloatStateOf(0f)}
    var inbound by remember{mutableStateOf<Book?>(null)}
    val capture=remember{Capture(ctx)};val foley=remember{Foley(ctx)};val scope=rememberCoroutineScope()
    val haptic=LocalHapticFeedback.current
    fun play(i:Int){foley.play(i,book.sounds);haptic.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.LongPress)}
    fun stop(){capture.cancel();recording=false;pending=false;level=0f}
    fun home(){stop();message="";screen="home";adding=false}
    fun write(b:Book,restore:Boolean=false):Boolean{
        if(blocked && !restore){message="Restore a valid backup before saving.";return false}
        return runCatching { disk.save(b);book=b;blocked=false;scope.launch{refreshWidgets(ctx)};true }.getOrElse{message="Could not save. Check the values and free storage space.";false}
    }
    fun review(raw:String){
        val parsed=Dictation.parse(raw,book.profile)
        val b=if(adding && draft.isNotEmpty()) Vault.gson.fromJson(draft,Bill::class.java).let{it.copy(lines=(it.lines+parsed.lines).take(100))} else parsed
        draft=Vault.gson.toJson(b);text="";adding=false;message="";screen="review";play(1)
    }
    val permission=rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()){message=if(it)"Microphone ready. Hold the control to speak." else "Microphone access is off. Type your job details below."}
    fun begin(){
        if(pending||recording)return
        screen="capture";message=""
        if(ContextCompat.checkSelfPermission(ctx,Manifest.permission.RECORD_AUDIO)!=PackageManager.PERMISSION_GRANTED){permission.launch(Manifest.permission.RECORD_AUDIO);return}
        recording=true;level=0f;play(0)
        capture.start({level=it},{text=it},{s->recording=false;pending=false;level=0f;review(s)},{err->recording=false;pending=false;level=0f;message=err})
    }
    fun release(){if(recording){recording=false;pending=true;capture.stop()}}
    val life=androidx.lifecycle.compose.LocalLifecycleOwner.current
    DisposableEffect(life){val ob=LifecycleEventObserver{_,e->if(e==Lifecycle.Event.ON_STOP){stop()}};life.lifecycle.addObserver(ob);onDispose{life.lifecycle.removeObserver(ob);capture.cancel();foley.close()}}
    LaunchedEffect(route,counter){if(route=="capture"){screen="capture";if(ContextCompat.checkSelfPermission(ctx,Manifest.permission.RECORD_AUDIO)==PackageManager.PERMISSION_GRANTED)begin()} else if(route=="unpaid"){screen="home";unpaid=true}}
    LaunchedEffect(pending){if(pending){kotlinx.coroutines.delay(6000);if(pending){stop();message="Dictation timed out. Review the text or try again."}}}
    val export=rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")){uri->if(uri!=null)runCatching{requireNotNull(ctx.contentResolver.openOutputStream(uri,"wt")).bufferedWriter().use{it.write(Vault.gson.toJson(book))}}.onSuccess{message="Backup saved."}.onFailure{message="Backup could not be saved."}}
    val restore=rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()){uri->if(uri!=null)runCatching{
        val bytes=requireNotNull(ctx.contentResolver.openInputStream(uri)).use{ stream-> val out=java.io.ByteArrayOutputStream();val buf=ByteArray(8192);while(true){val n=stream.read(buf);if(n<0)break;require(out.size()+n<=8*1024*1024);out.write(buf,0,n)};out.toByteArray()}
        inbound=Vault.decode(bytes.toString(Charsets.UTF_8))
    }.onFailure{message="This file is not a valid InVoice v1 backup. Your ledger is unchanged."}}
    BackHandler(enabled=screen!="home"){if(screen=="capture" && adding){stop();screen="review";adding=false}else home()}
    val ink=palette(book.theme)
    CompositionLocalProvider(LocalInk provides ink){
    MaterialTheme(colorScheme=lightColorScheme(primary=ink.text,onPrimary=ink.paper,surface=ink.paper,onSurface=ink.text,background=ink.paper,onBackground=ink.text,onSurfaceVariant=ink.quiet,outline=ink.border,surfaceContainer=ink.surface)){
        Column(Modifier.fillMaxSize().background(ink.paper).safeDrawingPadding().imePadding()){
        Row(Modifier.fillMaxWidth().padding(horizontal=20.dp,vertical=12.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)){
            Mark(32);Text("InVoice",color=ink.text,fontWeight=FontWeight.Bold,fontSize=22.sp,modifier=Modifier.weight(1f))
            TextButton(onClick={if(screen=="home"){message="";screen="settings"}else if(screen=="capture" && adding){stop();screen="review";adding=false}else home()}){Text(if(screen=="home")"Settings" else "Close")}
        }
        HorizontalDivider(color=ink.border)
        key(screen){
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(20.dp),verticalArrangement=Arrangement.spacedBy(12.dp)){
            if(message.isNotBlank())Text(message,modifier=Modifier.semantics{liveRegion=LiveRegionMode.Polite}.fillMaxWidth().background(ink.surface).padding(12.dp),color=ink.text)
            when(screen){
                "home"->{
                    Kicker("FIELD DESK   /   "+LocalDate.now());Head("Your ledger")
                    val open=book.invoices.filter{!it.paid}.groupBy{it.issuer.currency}
                    Surface(color=ink.surface,border=BorderStroke(1.dp,ink.border),shape=RoundedCornerShape(12.dp)){
                        Column(Modifier.fillMaxWidth().padding(18.dp),verticalArrangement=Arrangement.spacedBy(8.dp)){Kicker("Outstanding");(if(open.isEmpty())mapOf(book.profile.currency to emptyList())else open).forEach{(cur,rows)->Text(cur+" "+fixed(rows.sumOf{it.total}),color=ink.text,fontFamily=FontFamily.Monospace,fontSize=27.sp)};Body(book.invoices.count{!it.paid}.toString()+" unpaid invoices")}
                    }
                    Action("New invoice",true){adding=false;text="";screen="capture";message=""}
                    Row(verticalAlignment=Alignment.CenterVertically){Box(Modifier.weight(1f)){Kicker(if(unpaid)"Unpaid invoices" else "Recent invoices")};TextButton(onClick={unpaid=!unpaid}){Text(if(unpaid)"Show all" else "Unpaid only")}}
                    val visible=book.invoices.filter{!unpaid||!it.paid}
                    if(visible.isEmpty())Body(if(book.invoices.isEmpty())"No invoices yet. Record a job or type the details to create your first one." else "All invoices are paid.")
                    visible.forEach{b->Surface(onClick={draft=Vault.gson.toJson(b);screen="review";message=""},color=ink.surface,shape=RoundedCornerShape(8.dp)){
                        Column(Modifier.fillMaxWidth().padding(14.dp)){Kicker(b.number+"   /   "+if(b.paid)"Paid" else if(b.due<LocalDate.now().toString())"Overdue" else "Unpaid");Text(b.client,color=ink.text,fontWeight=FontWeight.Bold,fontSize=19.sp);Body(b.issuer.currency+" "+fixed(b.total)+"   ·   due "+b.due)}
                    }}
                }
                "capture"->{
                    Kicker("01   /   CAPTURE");Head(if(adding)"Add another item" else "Speak the job")
                    Body("Hold the recorder, say the client, work and price, then release to review.")
                    Recorder(recording,pending,level,::begin,::release)
                    OutlinedTextField(text,{text=it.take(6000)},enabled=!recording&&!pending,label={Text("Job details")},placeholder={Text("Invoice Marcus Vance 480 dollars for panel repair, plus 95 dollars for parts, due in seven days.")},minLines=3,modifier=Modifier.fillMaxWidth())
                    Action("Review items",true,text.isNotBlank()&&!recording&&!pending){review(text)}
                    Action("Enter items manually",enabled=!recording&&!pending){if(!adding)draft=Vault.gson.toJson(Bill(issuer=book.profile));adding=false;screen="review"}
                }
                "review"-> Editor(Vault.gson.fromJson(draft,Bill::class.java),book,{b->draft=Vault.gson.toJson(b);adding=true;text="";screen="capture"},
                    {b,share->if(write(book.put(b))){draft=Vault.gson.toJson(b);if(share){runCatching{sharePdf(ctx,b);play(1)}.onFailure{message="Invoice saved. PDF sharing failed."}}else{home();message="Invoice saved.";play(2)}}},{message=it})
                "settings"->{
                    Kicker("FIELD DESK   /   SETTINGS");Head("Workshop")
                    Action("Business profile & tax"){screen="profile";message=""}
                    Action("Account"){screen="account";message=""}
                    Action("Field guide"){screen="guide";message=""}
                    Kicker("Appearance");themes.forEach{t->Action((if(t==book.theme)"Selected · " else "")+t){write(book.copy(theme=t))}}
                    Action(if(book.sounds)"Sound cues on" else "Sound cues off"){write(book.copy(sounds=!book.sounds))}
                    Kicker("Data portability");Body("Backups include client and payment details. Save the file somewhere private.")
                    Action("Export JSON backup",enabled=!blocked){export.launch("InVoice-backup.json")}
                    Action("Restore JSON backup"){restore.launch(arrayOf("application/json","text/plain","application/octet-stream"))}
                }
                "profile"->ProfileEditor(book.profile,{p->if(write(book.copy(profile=p,taxPresets=(book.taxPresets+p.taxBps).distinct()))){home();message="Profile saved."}},{message=it})
                "guide"->Guide()
                "account"->AccountScreen()
            }
            Spacer(Modifier.height(18.dp))
        }}
        }
        inbound?.let{incoming->AlertDialog(onDismissRequest={inbound=null},title={Text("Merge backup?")},text={Text("Import "+incoming.invoices.size+" invoices and use the backup profile and settings. Existing invoices with matching IDs are kept.")},confirmButton={TextButton(onClick={if(write(book.merge(incoming),true))message="Backup merged.";inbound=null}){Text("Merge")}},dismissButton={TextButton(onClick={inbound=null}){Text("Cancel")}})}
    }}
}
@Composable fun Recorder(active:Boolean,pending:Boolean,amplitude:Float,start:()->Unit,end:()->Unit){
    val p=LocalInk.current;val begin by rememberUpdatedState(start);val finish by rememberUpdatedState(end)
    val scale by animateFloatAsState(if(active).975f else 1f,spring(dampingRatio=.65f),label="spring")
    var bars by remember{mutableStateOf(List(32){.035f})}
    val latest by rememberUpdatedState(amplitude)
    LaunchedEffect(active){if(active)while(true){withFrameMillis{bars=bars.drop(1)+latest.coerceAtLeast(.035f)}}else bars=List(32){.035f}}
    Column(Modifier.fillMaxWidth().scale(scale).background(p.accent,RoundedCornerShape(14.dp)).semantics(mergeDescendants=true){role=Role.Button;onClick(label=if(active)"Stop dictation" else "Start dictation"){if(active)finish()else begin();true}}
        .pointerInput(Unit){detectTapGestures(onPress={begin();tryAwaitRelease();finish()})}.padding(20.dp),horizontalAlignment=Alignment.CenterHorizontally){
        Canvas(Modifier.fillMaxWidth().height(42.dp)){bars.forEachIndexed{i,v->val x=(i+.5f)*size.width/32;val h=(v*size.height*.47f).coerceAtLeast(1.6f);drawLine(p.onAccent,Offset(x,size.height/2-h),Offset(x,size.height/2+h),4f,StrokeCap.Round)}}
        Text(if(active)"Listening · release to finish" else if(pending)"Finishing transcript…" else "Hold to record",color=p.onAccent,fontWeight=FontWeight.Bold,fontSize=19.sp)
    }
    if(active)Action("Finish recording"){finish()}
}
@Composable fun Guide(){
    var n by rememberSaveable{mutableIntStateOf(0)}
    Kicker("FIELD GUIDE   /   0"+(n+1));Head(listOf("Capture a job","Check the draft","Send the invoice")[n])
    key(n){AndroidView(factory={c->VideoView(c).apply{setVideoURI(Uri.parse("android.resource://"+c.packageName+"/"+listOf(R.raw.capture,R.raw.review,R.raw.dispatch)[n]));setOnPreparedListener{it.isLooping=true;start()};setOnTouchListener{_,e->if(e.action==0){if(isPlaying)pause() else start()};true}}},modifier=Modifier.fillMaxWidth().aspectRatio(16f/9f))}
    Body(listOf("Hold to dictate the client, items, prices and terms.","Review every line, quantity and tax rate before saving.","Share a local PDF with the client using an app you choose.")[n])
    Action(if(n==2)"Replay guide" else "Next step"){n=(n+1)%3}
}
