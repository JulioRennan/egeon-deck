"""O ouvido e a voz do modo voz: escuta o microfone, transcreve com o Parakeet,
sintetiza com o Pokka e toca. Protótipo de docs/05-voz.md.

Uma linha JSON por pedido, no stdin:
  {"mic": true}                                        escuta (false: para e descarta)
  {"mic": true, "talk": false}                         escuta só para ditar
  {"finish": true}                                     para e transcreve o que falta
  {"id": 1, "voice": "female", "pieces": ["…", "…"]}   fala
  {"stop": true}                                       cala
No stdout, {"event": …}:
  ready        o microfone abriu e já ouve (a cada abertura); a transcrição e a
               voz podem ainda estar carregando, e o que você disser espera por elas
  hearing · heard{text} · finished · playing{id} · end{id} · error{id?, message}
  silent{on}   o microfone só entrega zeros (sem permissão, ou mudo no aparelho)
O stdin fechado é o pedido de saída.
"""

import json
import os
import queue
import sys
import threading
import time
from pathlib import Path

HOME = Path(__file__).resolve().parent
# O `-I` do Python tira a pasta do script do caminho de import.
sys.path.insert(0, str(HOME))

import numpy as np  # noqa: E402
import sounddevice as sd  # noqa: E402

RATE = 24000
MIC_RATE = 16000
# Folga da saída de som, em segundos. Com a do sistema, um engasgo de 100 ms do Mac
# já picotava a fala; com esta, nem 160 ms.
CUSHION = 0.12
# 50 ms: de quanto em quanto a fala confere se foi interrompida.
STEP = RATE // 20
BLOCK = 512
VOICES = ("female", "male")
# Silêncio entre dois pedaços: cada um é sintetizado sozinho, sem a pausa do ponto.
GAP = np.zeros(int(RATE * 0.28), dtype=np.float32)
# Quanto de silêncio encerra a sua vez. Menos corta quem pensa no meio da frase.
TURN_SILENCE = 1.0
# O detector só percebe a fala com ela já começada, e o que ele entrega vem sem a
# primeira palavra: a transcrição recebe também este tanto de antes.
LEAD = int(MIC_RATE * 0.8)
# Numa caixa de som o microfone ouviria o próprio agente, e sem cancelamento de
# eco ele se interromperia sozinho: só com fone dá para interromper falando.
HEADPHONES = ("fone", "headphone", "headset", "airpods", "buds", "earphone", "earbuds")
# O fim da fala ainda ecoa na sala depois de o áudio acabar.
ECHO_TAIL = 0.35


# Na fila do microfone: transcreva o que falta e avise.
FINISH = object()


class Heard:
    """O detector de fala, com o som recente guardado para devolver o começo."""

    KEEP = 130 * MIC_RATE

    def __init__(self, vad):
        self.vad = vad
        self.reset()

    def reset(self):
        self.vad.reset()
        self.sound = np.zeros(0, dtype=np.float32)
        self.base = 0
        self.taken = 0

    def feed(self, block):
        self.vad.accept_waveform(block)
        self.sound = np.concatenate([self.sound, block])
        extra = len(self.sound) - self.KEEP
        # Em pedaços grandes: cortar a cada bloco copiaria tudo sempre.
        if extra > 10 * MIC_RATE:
            self.sound = self.sound[extra:]
            self.base += extra

    def speeches(self):
        """As falas que já acabaram."""
        while not self.vad.empty():
            start, size = self.vad.front.start, len(self.vad.front.samples)
            self.vad.pop()
            begin = max(start - LEAD, self.taken, self.base)
            self.taken = start + size
            yield self.sound[begin - self.base : self.taken - self.base]


def tell(**event):
    sys.stdout.write(json.dumps(event) + "\n")
    sys.stdout.flush()


class Engine:
    def __init__(self):
        from pokka import PokkaTTS

        self.tts = PokkaTTS.from_pretrained(str(HOME / "pokka"))
        # O timbre de cada voz, já no formato do modelo.
        self.voices = {name: np.load(HOME / "voices" / f"{name}.npy") for name in VOICES}

    def stream(self, text, voice):
        return self.tts.stream(text, "pt", voice=self.voices[voice], variety="pt-BR")


class Voice:
    def __init__(self):
        self.orders = queue.Queue()
        self.blocks = queue.Queue()
        # Sobe a cada "stop": a síntese em curso vê que ficou velha e desiste.
        self.epoch = 0
        self.mic = None
        self.hearing = False
        self.playing = False
        self.deaf_until = 0.0
        self.headphones = False
        # O microfone já ouve: só então a carga pesada começa.
        self.hears = threading.Event()
        # Alguém vai falar: quem só dita não paga a carga da voz.
        self.talks = threading.Event()
        self.recognizer = None
        self.recognizer_ready = threading.Event()

    # --- o que o core pede

    def listen(self):
        # Em bytes: sem locale no ambiente, o texto do stdin não seria UTF-8.
        for line in sys.stdin.buffer:
            try:
                order = json.loads(line)
            except ValueError:
                continue
            if order.get("stop"):
                self.epoch += 1
            elif order.get("finish"):
                self.close_mic(FINISH)
            elif "mic" in order:
                if order["mic"] and order.get("talk", True):
                    self.talks.set()
                try:
                    self.open_mic() if order["mic"] else self.close_mic()
                except Exception as error:
                    tell(event="error", message=f"não abri o microfone: {error}")
            else:
                self.talks.set()
                self.orders.put((self.epoch, order))
        os._exit(0)

    # --- o microfone

    def open_mic(self):
        if self.mic is not None:
            return
        if not self.playing:
            # A lista de aparelhos é lida uma vez só: sem isto, o fone ligado
            # depois não existiria.
            sd._terminate()
            sd._initialize()
        name = sd.query_devices(kind="output")["name"].lower()
        self.headphones = any(word in name for word in HEADPHONES)
        self.mic = sd.InputStream(
            samplerate=MIC_RATE, channels=1, dtype="float32", blocksize=BLOCK,
            callback=lambda data, *_: self.blocks.put(data[:, 0].copy()),
        )
        self.mic.start()

    def close_mic(self, then=None):
        mic, self.mic = self.mic, None
        if mic is not None:
            # O `stop` ainda entrega o fim da frase; o `abort` a joga fora.
            mic.stop() if then is FINISH else mic.abort()
            mic.close()
        self.blocks.put(then)

    def load_recognizer(self):
        try:
            import sherpa_onnx as sherpa

            stt = HOME / "stt"
            self.recognizer = sherpa.OfflineRecognizer.from_transducer(
                encoder=str(stt / "encoder.int8.onnx"),
                decoder=str(stt / "decoder.int8.onnx"),
                joiner=str(stt / "joiner.int8.onnx"),
                tokens=str(stt / "tokens.txt"),
                model_type="nemo_transducer", num_threads=4,
            )
        except Exception as error:
            tell(event="error", message=f"não carreguei a transcrição: {error}")
        self.recognizer_ready.set()

    def ears(self):
        try:
            import sherpa_onnx as sherpa

            stt = HOME / "stt"
            config = sherpa.VadModelConfig()
            config.silero_vad.model = str(stt / "silero_vad.onnx")
            config.silero_vad.threshold = 0.5
            config.silero_vad.min_silence_duration = TURN_SILENCE
            config.silero_vad.min_speech_duration = 0.3
            config.silero_vad.max_speech_duration = 90
            config.sample_rate = MIC_RATE
            vad = Heard(sherpa.VoiceActivityDetector(config, buffer_size_in_seconds=120))
        except Exception as error:
            tell(event="error", message=f"não carreguei a escuta: {error}")
            return

        zeros, silent, fresh = 0, False, True
        while True:
            block = self.blocks.get()
            if block is None or block is FINISH:
                if block is FINISH:
                    vad.vad.flush()
                    if not self.transcribe(vad):
                        return
                    tell(event="finished")
                vad.reset()
                self.hearing, zeros, fresh = False, 0, True
                continue
            if fresh:
                fresh = False
                self.hears.set()
                tell(event="ready")
            zeros = 0 if block.any() else zeros + 1
            if silent != (zeros * BLOCK > 2 * MIC_RATE):
                silent = not silent
                tell(event="silent", on=silent)
            deaf = self.playing or time.time() < self.deaf_until
            if deaf and not self.headphones:
                vad.reset()
                continue
            vad.feed(block)
            if vad.vad.is_speech_detected() and not self.hearing:
                self.hearing = True
                # Corta aqui, sem esperar o core: a interrupção é imediata.
                self.epoch += 1
                tell(event="hearing")
            if not self.transcribe(vad):
                return

    def transcribe(self, vad):
        """As falas que já acabaram. Falso: não há transcrição."""
        for samples in vad.speeches():
            self.recognizer_ready.wait()
            if self.recognizer is None:
                return False
            stream = self.recognizer.create_stream()
            stream.accept_waveform(MIC_RATE, samples)
            self.recognizer.decode_stream(stream)
            self.hearing = False
            tell(event="heard", text=stream.result.text.strip())
        return True

    # --- a fala

    def play(self, chunks, epoch, order):
        first = True
        # Aberta por fala: segue a saída padrão da última vez que o microfone abriu.
        with sd.OutputStream(
            samplerate=RATE, channels=1, dtype="float32", latency=CUSHION
        ) as out:
            for chunk in chunks:
                for start in range(0, len(chunk), STEP):
                    if self.epoch != epoch:
                        out.abort()
                        return
                    if first:
                        first, self.playing = False, True
                        tell(event="playing", id=order["id"])
                    out.write(chunk[start : start + STEP].reshape(-1, 1))

    def synth(self, engine, order, epoch, out):
        """Numa fila, para a síntese correr na frente do que toca."""
        voice = order["voice"]
        try:
            for piece in order["pieces"]:
                for wav in engine.stream(piece, voice):
                    if self.epoch != epoch:
                        return
                    out.put(np.clip(np.asarray(wav, dtype=np.float32).reshape(-1), -1, 1))
                out.put(GAP)
        except Exception as error:  # a fala seguinte ainda pode sair
            out.put(error)
        finally:
            out.put(None)

    def say(self, engine, order, epoch):
        ready = queue.Queue()

        def chunks():
            while (item := ready.get()) is not None:
                if isinstance(item, Exception):
                    raise item
                yield item

        failure = []

        def play():
            try:
                self.play(chunks(), epoch, order)
            except Exception as error:
                failure.append(error)

        # Quem toca vai na thread; a síntese fica na principal, que carregou o modelo.
        player = threading.Thread(target=play, daemon=True)
        player.start()
        self.synth(engine, order, epoch, ready)
        player.join()
        self.deaf_until = time.time() + ECHO_TAIL
        self.playing = False
        if failure:
            raise failure[0]

    def run(self):
        threading.Thread(target=self.listen, daemon=True).start()
        threading.Thread(target=self.ears, daemon=True).start()
        started = time.time()
        # Ouvir vem antes: os modelos levam segundos, o microfone não.
        self.hears.wait(3)
        print(f"ouvindo em {time.time() - started:.1f} s", file=sys.stderr, flush=True)
        threading.Thread(target=self.load_recognizer, daemon=True).start()
        self.talks.wait()
        engine = Engine()
        # A primeira síntese compila o modelo: aqui, e não na sua primeira resposta.
        for _ in engine.stream("Pronto.", "female"):
            pass
        self.recognizer_ready.wait()
        print(f"carregado em {time.time() - started:.1f} s", file=sys.stderr, flush=True)
        while True:
            epoch, order = self.orders.get()
            # Quem já voltou a falar não quer ouvir a resposta anterior.
            if epoch != self.epoch or self.hearing:
                continue
            try:
                self.say(engine, order, epoch)
                if epoch == self.epoch:
                    tell(event="end", id=order["id"])
            except Exception as error:
                tell(event="error", id=order["id"], message=f"a voz falhou: {error}")


if __name__ == "__main__":
    Voice().run()
