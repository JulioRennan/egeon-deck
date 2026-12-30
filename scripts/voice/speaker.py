"""O ouvido e a voz do modo voz: escuta o microfone, transcreve com o Parakeet,
sintetiza com o Pokka e toca. Protótipo de docs/05-voz.md.

Uma linha JSON por pedido, no stdin:
  {"mic": true}                                        escuta (false: para e descarta)
  {"mic": true, "talk": false}                         escuta só para ditar
  {"finish": true}                                     para e transcreve o que falta
  {"id": 1, "voice": "female", "pieces": ["…", "…"]}   fala
  {"id": 1, "voice": "female", "word": "…"}            fala uma palavra só
       com "more": true a fala fica aberta, e o próximo pedido com o mesmo id a continua
  {"stop": true}                                       cala
No stdout, {"event": …}:
  ready        o microfone abriu e já ouve (a cada abertura); a transcrição e a
               voz podem ainda estar carregando, e o que você disser espera por elas
  hearing · heard{text, late_ms} · finished · playing{id} · end{id} · error{id?, message}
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
# 30 ms: o cancelador de eco trabalha de 10 em 10.
BLOCK = 480
VOICES = ("female", "male")
# Silêncio entre dois pedaços: cada um é sintetizado sozinho, sem a pausa do ponto.
GAP = np.zeros(int(RATE * 0.28), dtype=np.float32)
# Quanto de silêncio encerra a sua vez. Menos corta quem pensa no meio da frase.
TURN_SILENCE = 1.0
# O detector só percebe a fala com ela já começada, e o que ele entrega vem sem a
# primeira palavra: a transcrição recebe também este tanto de antes.
LEAD = int(MIC_RATE * 0.8)
# Interromper falando por cima. Do eco cancelado sobra um fio de voz, e o detector de
# fala não liga para volume; aqui conta o volume: som a menos de QUIETER dB do seu
# costume, em NEED dos últimos WINDOW blocos. Em 80 cenas com eco simulado: nenhum
# corte à toa, nenhuma voz perdida, 0,6 s até calar (docs/05-voz.md).
QUIETER = 16
WINDOW, NEED = 10, 6
# O cancelador aprende a sala ouvindo o agente; até aqui, a sobra ainda engana.
LEARNING = 2.0
# E a cada fala nova ele se acerta de novo, por este tanto.
SETTLE = 0.6
# O seu volume enquanto você ainda não disse nada, em dB.
USUAL = -26.0
# Quanto de antes do corte vai para o detector: o começo do que você disse.
REPLAY = int(MIC_RATE * 1.2)
# Cortou e não era fala: depois disto a conversa segue.
DOUBT = 1.5
# O fim da fala ainda ecoa na sala depois de o áudio acabar.
ECHO_TAIL = 0.35


# Na fila do microfone: transcreva o que falta e avise.
FINISH = object()


def level(sound):
    return 20 * np.log10(np.sqrt(np.mean(np.square(sound))) + 1e-6)


class Echo:
    """Tira do microfone o que saiu na caixa de som, para dar para interromper
    falando por cima."""

    def __init__(self):
        from livekit import rtc

        self.frame = rtc.AudioFrame
        self.apm = rtc.AudioProcessingModule(
            echo_cancellation=True, noise_suppression=True, high_pass_filter=True
        )
        self.lock = threading.Lock()
        self.forget()
        self.usual = USUAL
        self.recent = [False] * WINDOW
        # Quanto de fala do agente o cancelador já ouviu.
        self.learned = 0.0
        self.settling = 0.0
        self.cleaned_at = 0.0

    def forget(self):
        """A fala foi cortada: o que não tocou não vira eco."""
        with self.lock:
            self.out = np.zeros(0, dtype=np.int16)

    @staticmethod
    def pcm(sound):
        return (np.clip(sound, -1, 1) * 32767).astype(np.int16)

    def played(self, sound):
        with self.lock:
            if not len(self.out):
                # O microfone anda de bloco em bloco, e a fala começa no meio de
                # um: sem esta espera, o atraso mudaria a cada fala, e o
                # cancelador teria de achá-lo de novo.
                late = min(max(time.time() - self.cleaned_at, 0), BLOCK / MIC_RATE)
                self.out = np.zeros(int(late * RATE), dtype=np.int16)
                self.settling = SETTLE
            self.out = np.concatenate([self.out, self.pcm(sound)])

    def clean(self, block):
        """O bloco sem o eco. O que toca entra no mesmo passo do microfone: é
        assim que o cancelador acha o atraso entre os dois."""
        self.cleaned_at = time.time()
        mic, far = MIC_RATE // 100, RATE // 100
        cleaned = []
        for start in range(0, len(block), mic):
            with self.lock:
                out, self.out = self.out[:far], self.out[far:]
            if out.any():
                self.learned += 0.01
                self.settling -= 0.01
            out = np.pad(out, (0, far - len(out)))
            self.apm.process_reverse_stream(self.frame(out.tobytes(), RATE, 1, far))
            heard = self.frame(bytearray(self.pcm(block[start : start + mic]).tobytes()), MIC_RATE, 1, mic)
            self.apm.process_stream(heard)
            cleaned.append(np.frombuffer(heard.data, dtype=np.int16).astype(np.float32) / 32767)
        return np.concatenate(cleaned)

    def over(self, cleaned):
        """Você falou por cima."""
        ready = self.learned >= LEARNING and self.settling <= 0
        self.recent = self.recent[1:] + [ready and level(cleaned) > self.usual - QUIETER]
        if sum(self.recent) < NEED:
            return False
        self.recent = [False] * WINDOW
        return True

    def learn(self, speech):
        """O seu volume, de uma fala sua com o agente calado."""
        usual = 0.5 * self.usual + 0.5 * level(speech)
        self.usual = min(max(usual, -45.0), -12.0)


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

    def feed(self, block, counts=True):
        """Sem `counts`, o som só fica guardado."""
        self.vad.accept_waveform(block if counts else np.zeros_like(block))
        self.sound = np.concatenate([self.sound, block])
        extra = len(self.sound) - self.KEEP
        # Em pedaços grandes: cortar a cada bloco copiaria tudo sempre.
        if extra > 10 * MIC_RATE:
            self.sound = self.sound[extra:]
            self.base += extra

    def replay(self):
        """O som recente era fala: passa de novo, agora pelo detector."""
        recent = self.sound[-REPLAY:]
        self.reset()
        self.feed(recent)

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


def pauses(sound):
    """Os silêncios de dentro do som, em amostras."""
    size = RATE // 100
    level = np.array([
        np.sqrt(np.mean(sound[at : at + size] ** 2))
        for at in range(0, len(sound) - size, size)
    ])
    if not len(level):
        return []
    quiet, found, start = level < max(0.006, 0.04 * level.max()), [], None
    for at, silent in enumerate(quiet):
        if silent and start is None:
            start = at
        elif not silent and start is not None:
            if start > 0 and at - start >= 8:
                found.append((start * size, at * size))
            start = None
    return found


# Palavra solta sai engolida ou vira outra coisa. Dita numa frase sai certa, e a
# pausa em volta é por onde se corta. Os dois-pontos seguram a pausa: em "eu
# digo, não" a voz emenda tudo. Os segundos são entre que pontos o silêncio de
# antes da palavra começa; fora disso, é um de dentro dela.
CARRIERS = (
    ("Olha só: {}, desse jeito.", 0.3, 0.5),
    ("Vamos lá: {}, com você.", 0.35, 0.6),
    ("Eu digo, {}, desse jeito.", 0.3, 0.6),
)
# O que a frase ainda dura, no mínimo, depois da palavra.
AFTER = 0.4


def alone(engine, word, voice):
    """O som de `word`, sem a frase em volta."""
    def spoken(text):
        return np.concatenate([
            np.asarray(wav, dtype=np.float32).reshape(-1)
            for wav in engine.stream(text, voice)
        ])

    for carrier, early, late in CARRIERS:
        sound = spoken(carrier.format(word))
        found = [p for p in pauses(sound) if len(sound) - p[1] >= AFTER * RATE]
        if len(found) >= 2 and early <= found[0][0] / RATE <= late:
            begin, end = found[0][1] - RATE // 25, found[-1][0] + RATE // 16
            if end - begin >= 0.3 * RATE:
                return sound[begin:end]
    # Sem onde cortar: repetida, ela ao menos sai inteira.
    return spoken(f"{word}, {word}.")


class Voice:
    def __init__(self):
        self.orders = queue.Queue()
        self.blocks = queue.Queue()
        # O pedido que chegou no lugar da continuação de uma fala.
        self.kept = None
        # Sobe a cada "stop": a síntese em curso vê que ficou velha e desiste.
        self.epoch = 0
        self.mic = None
        self.wants_mic = False
        self.hearing = False
        self.playing = False
        self.echo_until = 0.0
        self.echo = None
        # O agente falava durante a sua última fala.
        self.over = False
        # Quando ele se calou sem se saber ainda se era fala.
        self.cut_at = None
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
                self.wants_mic = self.wants_mic or order["mic"]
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
        # Quem só vai falar (ouvir uma palavra do dicionário) não paga por ela.
        self.hears.wait()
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
            self.echo = Echo()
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
                self.hearing, self.cut_at, zeros, fresh = False, None, 0, True
                continue
            if fresh:
                fresh = False
                self.hears.set()
                tell(event="ready")
            zeros = 0 if block.any() else zeros + 1
            if silent != (zeros * BLOCK > 2 * MIC_RATE):
                silent = not silent
                tell(event="silent", on=silent)
            cleaned = self.echo.clean(block)
            echoes = self.playing or time.time() < self.echo_until
            if echoes and not self.hearing:
                vad.feed(cleaned, False)
                if self.echo.over(cleaned):
                    self.over = True
                    self.cut_at = time.time()
                    self.heard_you()
                    vad.replay()
            else:
                vad.feed(cleaned if echoes else block)
            if vad.vad.is_speech_detected():
                self.cut_at = None
                if not self.hearing:
                    self.heard_you()
            elif self.cut_at is not None and time.time() - self.cut_at > DOUBT:
                self.cut_at, self.hearing, self.over = None, False, False
                tell(event="heard", text="")
            if not self.transcribe(vad):
                return

    def heard_you(self):
        self.hearing = True
        # Corta aqui, sem esperar o core: a interrupção é imediata.
        self.epoch += 1
        tell(event="hearing")

    def transcribe(self, vad):
        """As falas que já acabaram. Falso: não há transcrição."""
        for samples in vad.speeches():
            ended = time.time() - TURN_SILENCE
            self.recognizer_ready.wait()
            if self.recognizer is None:
                return False
            stream = self.recognizer.create_stream()
            stream.accept_waveform(MIC_RATE, samples)
            self.recognizer.decode_stream(stream)
            if not self.over and self.echo is not None:
                self.echo.learn(samples[LEAD:])
            self.over = False
            self.hearing, self.cut_at = False, None
            tell(event="heard", text=stream.result.text.strip(),
                 late_ms=int((time.time() - ended) * 1000))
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
                        if self.echo is not None:
                            self.echo.forget()
                        return
                    if first:
                        first, self.playing = False, True
                        tell(event="playing", id=order["id"])
                    piece = chunk[start : start + STEP]
                    if self.echo is not None:
                        self.echo.played(piece)
                    out.write(piece.reshape(-1, 1))

    def synth(self, engine, order, epoch, out):
        """Numa fila, para a síntese correr na frente do que toca."""
        voice = order["voice"]
        try:
            while order is not None:
                if "word" in order:
                    out.put(np.clip(alone(engine, order["word"], voice), -1, 1))
                    return
                for piece in order["pieces"]:
                    for wav in engine.stream(piece, voice):
                        if self.epoch != epoch:
                            return
                        out.put(np.clip(np.asarray(wav, dtype=np.float32).reshape(-1), -1, 1))
                    out.put(GAP)
                order = self.following(order, epoch)
        except Exception as error:  # a fala seguinte ainda pode sair
            out.put(error)
        finally:
            out.put(None)

    def following(self, order, epoch):
        """A continuação da fala, assim que chegar. Nada: acabou, ou foi calada."""
        while order.get("more") and self.epoch == epoch:
            try:
                got = self.orders.get(timeout=0.05)
            except queue.Empty:
                continue
            if got[1]["id"] == order["id"]:
                return got[1]
            self.kept = got
            return None
        return None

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
        self.echo_until = time.time() + ECHO_TAIL
        self.playing = False
        if failure:
            raise failure[0]

    def run(self):
        threading.Thread(target=self.listen, daemon=True).start()
        threading.Thread(target=self.ears, daemon=True).start()
        started = time.time()
        threading.Thread(target=self.load_recognizer, daemon=True).start()
        self.talks.wait()
        if self.wants_mic:
            # Ouvir vem antes: os modelos levam segundos, o microfone não.
            self.hears.wait(3)
        engine = Engine()
        # A primeira síntese compila o modelo: aqui, e não na sua primeira resposta.
        for _ in engine.stream("Pronto.", "female"):
            pass
        print(f"carregado em {time.time() - started:.1f} s", file=sys.stderr, flush=True)
        while True:
            (epoch, order), self.kept = self.kept or self.orders.get(), None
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
