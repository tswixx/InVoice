import SwiftUI
import Speech
import AVFAudio
import CoreHaptics
import Accelerate

final class Capture: ObservableObject {
    @Published var active=false;@Published var finishing=false;@Published var level:CGFloat=0
    private let engine=AVAudioEngine()
    private var task:SFSpeechRecognitionTask?, request:SFSpeechAudioBufferRecognitionRequest?, tapped=false, token=UUID()
    private var recognizer:SFSpeechRecognizer?
    func cancel() {
        token=UUID();if engine.isRunning {engine.stop()}
        if tapped {engine.inputNode.removeTap(onBus:0);tapped=false}
        request?.endAudio();task?.cancel();task=nil;request=nil;recognizer=nil
        if active || finishing {try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)}
        active=false;finishing=false;level=0
    }
    func start(partial:@escaping(String)->Void,done:@escaping(String)->Void,error:@escaping(String)->Void) {
        guard !active && !finishing else {return}
        let mic=AVAudioSession.sharedInstance()
        guard SFSpeechRecognizer.authorizationStatus() == .authorized && mic.recordPermission == .granted else {
            if SFSpeechRecognizer.authorizationStatus() == .denied || SFSpeechRecognizer.authorizationStatus() == .restricted || mic.recordPermission == .denied {
                error("Microphone or speech access is off. Type below or change access in Settings.");return
            }
            SFSpeechRecognizer.requestAuthorization{_ in mic.requestRecordPermission{_ in DispatchQueue.main.async{error("Permission request finished. Hold again to record, or type below.")}}};return
        }
        guard let r=SFSpeechRecognizer(locale:Locale(identifier:"en-US")),r.isAvailable,r.supportsOnDeviceRecognition else {error("On-device English dictation is unavailable. Type the job details below.");return}
        cancel();let generation=token;recognizer=r
        do {
            try mic.setCategory(.record,mode:.measurement);try mic.setActive(true)
            active=true
            let req=SFSpeechAudioBufferRecognitionRequest();request=req;req.requiresOnDeviceRecognition=true;req.shouldReportPartialResults=true
            let input=engine.inputNode,format=input.outputFormat(forBus:0)
            guard format.sampleRate>0 && format.channelCount>0 else {throw Fault.storage}
            input.installTap(onBus:0,bufferSize:AVAudioFrameCount(max(256,format.sampleRate/60)),format:format){[weak self] buf,_ in
                req.append(buf)
                guard let data=buf.floatChannelData?[0],buf.frameLength>0 else{return}
                var rms:Float=0;vDSP_rmsqv(data,1,&rms,vDSP_Length(buf.frameLength))
                let norm=CGFloat(min(1,max(0,(20*log10(max(rms,0.00001))+60)/60)))
                DispatchQueue.main.async{if self?.token==generation{self?.level=norm}}
            };tapped=true
            task=r.recognitionTask(with:req){[weak self] result,failure in DispatchQueue.main.async{
                guard let self,self.token==generation else{return}
                if let result {let words=result.bestTranscription.formattedString;partial(words)
                    if result.isFinal {self.cancel();if words.isEmpty{error("No words captured. Try again or type below.")}else{done(words)};return}}
                if failure != nil {self.cancel();error("Dictation ended. Review any text below or try again.")}
            }}
            engine.prepare();try engine.start()
        } catch {cancel();error("Microphone unavailable. You can type the same job details.")}
    }
    func stop(_ timedOut:@escaping()->Void) {
        guard active else{return};active=false;finishing=true
        engine.stop();if tapped{engine.inputNode.removeTap(onBus:0);tapped=false};request?.endAudio()
        let generation=token
        DispatchQueue.main.asyncAfter(deadline:.now()+6){[weak self] in if self?.token==generation && self?.finishing==true{self?.cancel();timedOut()}}
    }
}
final class Foley {
    private var players=[String:AVAudioPlayer]();private var haptics:CHHapticEngine?
    init(){for name in ["relay","paper","chime"]{if let url=Bundle.main.url(forResource:name,withExtension:"wav"),let p=try? AVAudioPlayer(contentsOf:url){p.volume=0.4;p.prepareToPlay();players[name]=p}}
        if CHHapticEngine.capabilitiesForHardware().supportsHaptics{haptics=try? CHHapticEngine()}}
    func play(_ name:String,sound:Bool){
        if let haptics {do{try haptics.start();let event=CHHapticEvent(eventType:.hapticTransient,parameters:[CHHapticEventParameter(parameterID:.hapticIntensity,value:0.35),CHHapticEventParameter(parameterID:.hapticSharpness,value:0.55)],relativeTime:0)
            try haptics.makePlayer(with:CHHapticPattern(events:[event],parameters:[])).start(atTime:0)}catch{}}
        if sound {try? AVAudioSession.sharedInstance().setCategory(.ambient);players[name]?.currentTime=0;players[name]?.play()}
    }
}
