package studio.invoice

import android.content.*
import android.os.Build
import android.os.Bundle
import android.speech.*
import android.media.*

class Capture(private val context:Context){
    private var recognizer:SpeechRecognizer?=null
    private var generation=0
    fun start(level:(Float)->Unit,partial:(String)->Unit,done:(String)->Unit,error:(String)->Unit){
        cancel()
        val session=generation
        if(Build.VERSION.SDK_INT<31 || !SpeechRecognizer.isOnDeviceRecognitionAvailable(context)){
            error("On-device English dictation is unavailable. Type the job details below.");return
        }
        try {
            val r=SpeechRecognizer.createOnDeviceSpeechRecognizer(context);recognizer=r
            r.setRecognitionListener(object:RecognitionListener{
                override fun onReadyForSpeech(params:Bundle?){}
                override fun onBeginningOfSpeech(){}
                override fun onRmsChanged(rmsdB:Float){if(generation==session)level(((rmsdB+2f)/12).coerceIn(0f,1f))}
                override fun onBufferReceived(buffer:ByteArray?){}
                override fun onEndOfSpeech(){}
                override fun onError(code:Int){if(generation==session){cancel();error("No usable transcript. Check the English speech pack, hold again, or type below.")}}
                override fun onResults(results:Bundle?){if(generation==session){val s=results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull().orEmpty();cancel();if(s.isBlank())error("No words captured. Try again or type below.") else done(s)}}
                override fun onPartialResults(results:Bundle?){if(generation==session)results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.let(partial)}
                override fun onEvent(eventType:Int,params:Bundle?){}
            })
            r.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL,RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE,"en-US").putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS,true))
        } catch(e:Exception){cancel();error("Microphone unavailable. You can type the same job details.")}
    }
    fun stop(){recognizer?.stopListening()}
    fun cancel(){generation++;recognizer?.destroy();recognizer=null}
}
class Foley(context:Context){
    private val audio=context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val pool=SoundPool.Builder().setMaxStreams(2).setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION).build()).build()
    private val bank=listOf(R.raw.relay,R.raw.paper,R.raw.chime).map{pool.load(context,it,1)}
    fun play(i:Int,on:Boolean){if(on && audio.ringerMode==AudioManager.RINGER_MODE_NORMAL)pool.play(bank[i],.45f,.45f,1,0,1f)}
    fun close(){pool.release()}
}
