package swmllm.support;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Comparator;
import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicInteger;

import me.zed_0xff.zombie_buddy.Exposer;
import se.krka.kahlua.integration.annotations.LuaMethod;

/**
 * OpenAI-compatible chat transport for Stay With Me.
 *
 * Lua owns the bridge files (in.txt/out.txt/chat.txt/results.txt); this class owns the HTTP
 * calls and the voice cache under the mod storage folder (mod_storage/staywithmellmsupport/voice).
 * The API key never leaves this process except in the Authorization header, and is never logged.
 *
 * Contract:
 *   configure(provider, host, model, key, timeoutSec)
 *   request(system, user, maxTokens, temperature) -> id
 *   poll() -> "id|ok|text" or nil, one result per call
 *   cancel(id)
 *   available() -> boolean
 *   test() -> id (prefixed "test-")
 *   models() -> id (prefixed "models-")
 *   ttsConfigure(host, model, voice, format, apiKey, timeoutSec)
 *   ttsRequest(text, speed, instructions) -> id (prefixed "tts-")
 *   ttsPreview(text, speed, instructions) -> id (prefixed "tts-", bypasses cache read)
 *   ttsPoll() -> "id|ok|text" or nil, one result per call
 *   ttsTest() -> id (prefixed "ttstest-")
 *   ttsModels(url, typeFilter) -> id (prefixed "ttsmodels-")
 *   ttsVoices(model) -> id (prefixed "ttsvoices-")
 *   voicePlay(file, x, y, z, volume, range, flat) -> "voice-<n>|<ms>" or "error:<code>"
 *   voiceUpdate(handle, x, y, z, volume) -> boolean
 *   voiceStop(handle) -> boolean
 *   voiceStopAll() -> boolean
 */
@Exposer.LuaClass(name = "LLM")
public final class LLM {
    private static final String PREFIX = "[SWM LLM] ";
    private static final int MAX_RESULTS = 32;
    private static final String OPENCODE_SESSION = "swm-" + UUID.randomUUID().toString();
    private static final String OPENCODE_USER_AGENT = "StayWithMeLLM/1.0";

    private static volatile String host = "";
    private static volatile String model = "";
    private static volatile String apiKey = "";
    private static volatile int timeoutSec = 30;

    private static final ExecutorService POOL = Executors.newFixedThreadPool(2);
    private static final Map<String, String> DONE = new ConcurrentHashMap<>();

    private static volatile String ttsHost = "";
    private static volatile String ttsModel = "";
    private static volatile String ttsVoice = "";
    private static volatile String ttsFormat = "mp3";
    private static volatile String ttsApiKey = "";
    private static volatile int ttsTimeoutSec = 30;
    private static volatile int ttsCacheDays = 7;
    private static final ExecutorService TTS_POOL = Executors.newFixedThreadPool(1);
    private static final Map<String, String> TTS_DONE = new ConcurrentHashMap<>();
    private static final Map<String, VoiceHandle> VOICES = new ConcurrentHashMap<>();
    private static final AtomicInteger VOICE_SEQ = new AtomicInteger(0);

    private static final class VoiceHandle {
        final long sound;
        final long channel;
        final String path;

        VoiceHandle(long sound, long channel, String path) {
            this.sound = sound;
            this.channel = channel;
            this.path = path;
        }
    }

    private LLM() {
    }

    @LuaMethod
    public static boolean available() {
        return true;
    }

    /**
     * Raises the hard-coded 2000-char cap on UITextBox2.textEntryMaxLength.
     * The field is public but not exposed to Lua (only static fields are), and there is
     * no setter, so reflection is the only way. Returns true on success.
     */
    @LuaMethod
    public static boolean setTextLimit(Object box, double limit) {
        if (box == null) {
            return false;
        }
        int value = (int) limit;
        if (value <= 0) {
            value = 20000;
        }
        try {
            java.lang.reflect.Field f = box.getClass().getField("textEntryMaxLength");
            f.setInt(box, value);
            return true;
        } catch (Exception e) {
            return false;
        }
    }

    @LuaMethod
    public static void configure(double provider, String h, String m, String k, double timeout) {
        host = trim(h);
        model = trim(m);
        apiKey = k == null ? "" : k.trim();
        int t = (int) timeout;
        timeoutSec = t > 0 ? t : 30;
    }

    @LuaMethod
    public static String request(String system, String user, double maxTokens, double temperature,
            String reasoningLevel, String reasoningDialect, boolean sendTemperature) {
        String id = UUID.randomUUID().toString();
        final String sys = system == null ? "" : system;
        final String usr = user == null ? "" : user;
        final int tokens = (int) maxTokens;
        final double temp = temperature;
        final String level = reasoningLevel;
        final String dialect = reasoningDialect;
        final boolean sendTemp = sendTemperature;
        POOL.submit(new Runnable() {
            @Override
            public void run() {
                put(id, call(sys, usr, tokens, temp, level, dialect, sendTemp));
            }
        });
        return id;
    }

    /**
     * Sends a packed message list. Each line is "role|hex", roles system/user/assistant.
     * Lua owns the file and the escaping; this only rebuilds the JSON array.
     */
    @LuaMethod
    public static String requestMessages(String packed, double maxTokens, double temperature,
            String reasoningLevel, String reasoningDialect, boolean sendTemperature) {
        String id = UUID.randomUUID().toString();
        final String body = packed == null ? "" : packed;
        final int tokens = (int) maxTokens;
        final double temp = temperature;
        final String level = reasoningLevel;
        final String dialect = reasoningDialect;
        final boolean sendTemp = sendTemperature;
        POOL.submit(new Runnable() {
            @Override
            public void run() {
                put(id, callPacked(body, tokens, temp, level, dialect, sendTemp));
            }
        });
        return id;
    }

    @LuaMethod
    public static String test(String reasoningLevel, String reasoningDialect, boolean sendTemperature) {
        String id = "test-" + UUID.randomUUID().toString();
        final String level = reasoningLevel;
        final String dialect = reasoningDialect;
        final boolean sendTemp = sendTemperature;
        final int tokens = reasoningActive(level, dialect) ? 64 : 8;
        POOL.submit(new Runnable() {
            @Override
            public void run() {
                put(id, call("You are a connection test.", "Reply with the single word OK.", tokens, 0.0, level, dialect, sendTemp));
            }
        });
        return id;
    }

    @LuaMethod
    public static String models() {
        String id = "models-" + UUID.randomUUID().toString();
        POOL.submit(new Runnable() {
            @Override
            public void run() {
                put(id, listModels());
            }
        });
        return id;
    }

    @LuaMethod
    public static String poll() {
        for (Map.Entry<String, String> e : DONE.entrySet()) {
            String key = e.getKey();
            String value = e.getValue();
            if (DONE.remove(key, value)) {
                return key + "|" + value;
            }
        }
        return null;
    }

    @LuaMethod
    public static void cancel(String id) {
        if (id != null) {
            DONE.remove(id);
            TTS_DONE.remove(id);
        }
    }

    private static void put(String id, String value) {
        if (DONE.size() >= MAX_RESULTS) {
            for (String key : DONE.keySet()) {
                DONE.remove(key);
                if (DONE.size() < MAX_RESULTS) {
                    break;
                }
            }
        }
        DONE.put(id, value == null ? "0|empty" : value);
    }

    private static boolean reasoningActive(String reasoningLevel, String reasoningDialect) {
        String level = normalize(reasoningLevel);
        String dialect = normalize(reasoningDialect);
        return !level.isEmpty() && !level.equals("off")
                && !dialect.isEmpty() && !dialect.equals("none");
    }

    private static String normalize(String value) {
        return value == null ? "" : value.trim().toLowerCase(Locale.ROOT);
    }

    private static void appendOptions(StringBuilder body, int maxTokens, double temperature,
            String reasoningLevel, String reasoningDialect, boolean sendTemperature) {
        int tokens = maxTokens > 0 ? maxTokens : 120;
        String level = normalize(reasoningLevel);
        String dialect = normalize(reasoningDialect);
        boolean active = reasoningActive(level, dialect);
        if (active && dialect.equals("openai")) {
            body.append("\"max_completion_tokens\":").append(tokens);
            body.append(",\"reasoning_effort\":\"").append(esc(level)).append("\"");
        } else if (active && dialect.equals("openrouter")) {
            body.append("\"max_tokens\":").append(tokens);
            if (sendTemperature) {
                body.append(",\"temperature\":").append(temperature);
            }
            body.append(",\"reasoning\":{\"effort\":\"").append(esc(level)).append("\"}");
        } else if (active && dialect.equals("effort")) {
            body.append("\"max_tokens\":").append(tokens);
            if (sendTemperature) {
                body.append(",\"temperature\":").append(temperature);
            }
            body.append(",\"reasoning_effort\":\"").append(esc(level)).append("\"");
        } else {
            body.append("\"max_tokens\":").append(tokens);
            if (sendTemperature) {
                body.append(",\"temperature\":").append(temperature);
            }
        }
    }

    private static String call(String system, String user, int maxTokens, double temperature,
            String reasoningLevel, String reasoningDialect, boolean sendTemperature) {
        StringBuilder body = new StringBuilder(256);
        body.append("{\"model\":\"").append(esc(model)).append("\",\"messages\":[");
        body.append("{\"role\":\"system\",\"content\":\"").append(esc(system)).append("\"},");
        body.append("{\"role\":\"user\",\"content\":\"").append(esc(user)).append("\"}],");
        appendOptions(body, maxTokens, temperature, reasoningLevel, reasoningDialect, sendTemperature);
        body.append("}");
        return post(body.toString());
    }

    private static String callPacked(String packed, int maxTokens, double temperature,
            String reasoningLevel, String reasoningDialect, boolean sendTemperature) {
        StringBuilder messages = new StringBuilder(512);
        int count = 0;
        for (String line : packed.split("\n")) {
            if (line.isEmpty()) {
                continue;
            }
            int bar = line.indexOf('|');
            if (bar <= 0) {
                continue;
            }
            String role = line.substring(0, bar).trim();
            if (!role.equals("system") && !role.equals("user") && !role.equals("assistant")) {
                continue;
            }
            String content = unhex(line.substring(bar + 1));
            if (count > 0) {
                messages.append(',');
            }
            messages.append("{\"role\":\"").append(role).append("\",\"content\":\"")
                .append(esc(content)).append("\"}");
            count++;
        }
        if (count == 0) {
            return "0|no messages";
        }
        StringBuilder body = new StringBuilder(messages.length() + 128);
        body.append("{\"model\":\"").append(esc(model)).append("\",\"messages\":[")
            .append(messages).append("],");
        appendOptions(body, maxTokens, temperature, reasoningLevel, reasoningDialect, sendTemperature);
        body.append("}");
        return post(body.toString());
    }

    private static boolean isOpenCodeGo(String url) {
        if (url == null) {
            return false;
        }
        String lower = url.toLowerCase(Locale.ROOT);
        return lower.contains("opencode.ai/zen/go/") || lower.endsWith("opencode.ai/zen/go");
    }

    private static void applyClientHeaders(HttpURLConnection c, String url) {
        if (!isOpenCodeGo(url)) {
            return;
        }
        c.setRequestProperty("User-Agent", OPENCODE_USER_AGENT);
        c.setRequestProperty("x-opencode-session", OPENCODE_SESSION);
    }

    private static String post(String body) {
        if (host == null || host.isEmpty()) {
            return "0|no host configured";
        }
        if (model == null || model.isEmpty()) {
            return "0|no model configured";
        }
        try {
            String url = host;
            while (url.endsWith("/")) {
                url = url.substring(0, url.length() - 1);
            }
            if (!url.endsWith("/chat/completions")) {
                url = url + "/chat/completions";
            }

            HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
            c.setRequestMethod("POST");
            c.setConnectTimeout(timeoutSec * 1000);
            c.setReadTimeout(timeoutSec * 1000);
            c.setDoOutput(true);
            c.setRequestProperty("Content-Type", "application/json");
            c.setRequestProperty("Accept", "application/json");
            if (apiKey != null && !apiKey.isEmpty()) {
                c.setRequestProperty("Authorization", "Bearer " + apiKey);
            }
            applyClientHeaders(c, url);
            byte[] payload = body.getBytes(StandardCharsets.UTF_8);
            try (OutputStream os = c.getOutputStream()) {
                os.write(payload);
            }

            int code = c.getResponseCode();
            InputStream is = (code >= 200 && code < 300) ? c.getInputStream() : c.getErrorStream();
            String resp = readAll(is);
            if (code < 200 || code >= 300) {
                return "0|HTTP " + code + ": " + shortErr(resp);
            }
            String content = extractContent(resp);
            if (content == null) {
                return "0|no content in reply";
            }
            content = content.trim();
            if (content.isEmpty()) {
                return "0|empty reply";
            }
            return "1|" + content;
        } catch (Exception e) {
            String msg = e.getMessage();
            return "0|" + e.getClass().getSimpleName() + (msg == null ? "" : ": " + msg);
        }
    }

    private static String listModels() {
        if (host == null || host.isEmpty()) {
            return "0|no host configured";
        }
        try {
            String url = host;
            while (url.endsWith("/")) {
                url = url.substring(0, url.length() - 1);
            }
            if (!url.endsWith("/models")) {
                url = url + "/models";
            }

            HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
            c.setRequestMethod("GET");
            c.setConnectTimeout(timeoutSec * 1000);
            c.setReadTimeout(timeoutSec * 1000);
            c.setRequestProperty("Accept", "application/json");
            if (apiKey != null && !apiKey.isEmpty()) {
                c.setRequestProperty("Authorization", "Bearer " + apiKey);
            }
            applyClientHeaders(c, url);

            int code = c.getResponseCode();
            InputStream is = (code >= 200 && code < 300) ? c.getInputStream() : c.getErrorStream();
            String resp = readAll(is);
            if (code < 200 || code >= 300) {
                return "0|HTTP " + code + ": " + shortErr(resp);
            }
            String ids = extractModelIds(resp);
            if (ids == null || ids.isEmpty()) {
                return "0|no models in reply";
            }
            return "1|" + ids;
        } catch (Exception e) {
            String msg = e.getMessage();
            return "0|" + e.getClass().getSimpleName() + (msg == null ? "" : ": " + msg);
        }
    }

    @LuaMethod
    public static void ttsConfigure(String h, String m, String v, String f, String k, double timeout, double cacheDays) {
        ttsHost = trim(h);
        ttsModel = trim(m);
        ttsVoice = trim(v);
        String fmt = trim(f).toLowerCase(Locale.ROOT);
        ttsFormat = fmt.isEmpty() ? "mp3" : fmt;
        ttsApiKey = k == null ? "" : k.trim();
        int t = (int) timeout;
        ttsTimeoutSec = t > 0 ? t : 30;
        int days = (int) cacheDays;
        if (days < 0) {
            days = 0;
        }
        if (days > 7) {
            days = 7;
        }
        ttsCacheDays = days;
    }

    @LuaMethod
    public static String ttsRequest(String text, double speed, String instructions) {
        return submitTTS(text, speed, instructions, true);
    }

    @LuaMethod
    public static String ttsPreview(String text, double speed, String instructions) {
        return submitTTS(text, speed, instructions, false);
    }

    private static String submitTTS(String text, double speed, String instructions, final boolean useCache) {
        String id = "tts-" + UUID.randomUUID().toString();
        final String body = text == null ? "" : text;
        final double spd = speed;
        final String instrV = trim(instructions);
        final String hostV = ttsHost;
        final String modelV = ttsModel;
        final String voiceV = ttsVoice;
        final String formatV = ttsFormat;
        final String keyV = ttsApiKey;
        final int timeout = ttsTimeoutSec;
        TTS_POOL.submit(new Runnable() {
            @Override
            public void run() {
                putTTS(id, ttsCall(body, spd, hostV, modelV, voiceV, formatV, keyV, timeout, useCache, instrV));
            }
        });
        return id;
    }

    @LuaMethod
    public static String ttsPoll() {
        for (Map.Entry<String, String> e : TTS_DONE.entrySet()) {
            String key = e.getKey();
            String value = e.getValue();
            if (TTS_DONE.remove(key, value)) {
                return key + "|" + value;
            }
        }
        return null;
    }

    @LuaMethod
    public static String ttsTest() {
        String id = "ttstest-" + UUID.randomUUID().toString();
        final String hostV = ttsHost;
        final String modelV = ttsModel;
        final String voiceV = ttsVoice;
        final String formatV = ttsFormat;
        final String keyV = ttsApiKey;
        final int timeout = ttsTimeoutSec;
        TTS_POOL.submit(new Runnable() {
            @Override
            public void run() {
                putTTS(id, ttsProbe(hostV, modelV, voiceV, formatV, keyV, timeout));
            }
        });
        return id;
    }

    @LuaMethod
    public static String ttsModels(String url, String typeFilter) {
        String id = "ttsmodels-" + UUID.randomUUID().toString();
        final String hostV = ttsHost;
        final String keyV = ttsApiKey;
        final int timeout = ttsTimeoutSec;
        final String target = url == null ? "" : url.trim();
        final String filter = typeFilter == null ? "" : typeFilter.trim();
        TTS_POOL.submit(new Runnable() {
            @Override
            public void run() {
                putTTS(id, listTTSModels(hostV, keyV, timeout, target, filter));
            }
        });
        return id;
    }

    @LuaMethod
    public static String ttsVoices(String model) {
        String id = "ttsvoices-" + UUID.randomUUID().toString();
        final String hostV = ttsHost;
        final String modelV = trim(model);
        final String keyV = ttsApiKey;
        final int timeout = ttsTimeoutSec;
        TTS_POOL.submit(new Runnable() {
            @Override
            public void run() {
                putTTS(id, listTTSVoices(hostV, modelV, keyV, timeout));
            }
        });
        return id;
    }

    @LuaMethod
    public static String voicePlay(String file, double x, double y, double z, double volume, double range, boolean flat) {
        if (file == null || file.isEmpty()) {
            return "error:bad_file";
        }
        try {
            String base = canonical(voiceDir());
            String basePrefix = base.endsWith(File.separator) ? base : base + File.separator;
            String path = canonical(new File(file));
            if (!path.startsWith(basePrefix)) {
                return "error:bad_file";
            }
            if (!new File(path).isFile()) {
                return "error:missing_file";
            }
            long sound = fmod.javafmod.FMOD_System_CreateSound(path, flat ? 520L : 4194832L);
            if (sound == 0L) {
                return "error:create";
            }
            long channel = fmod.javafmod.FMOD_System_PlaySound(sound, true);
            if (channel == 0L) {
                try {
                    fmod.javafmod.FMOD_Sound_Release(sound);
                } catch (Throwable ignored) {
                }
                return "error:play";
            }
            if (!flat) {
                try {
                    fmod.fmod.FMODManager man = fmod.fmod.FMODManager.instance;
                    if (man != null) {
                        fmod.javafmod.FMOD_Channel_SetChannelGroup(channel, man.channelGroupInGameNonBankSounds);
                    }
                } catch (Throwable ignored) {
                }
                fmod.javafmod.FMOD_Channel_Set3DMinMaxDistance(channel, 1.5F, (float) Math.max(2.5, range));
                fmod.javafmod.FMOD_Channel_Set3DAttributes(channel, (float) x, (float) y, (float) (z * 3.0), 0.0F, 0.0F, 0.0F);
                fmod.javafmod.FMOD_Channel_Set3DOcclusion(channel, 0.0F, 0.0F);
            }
            fmod.javafmod.FMOD_Channel_SetPriority(channel, 3);
            fmod.javafmod.FMOD_Channel_SetVolume(channel, (float) clampVolume(volume));
            fmod.javafmod.FMOD_Channel_SetPaused(channel, false);
            long ms = 0L;
            try {
                ms = fmod.javafmod.FMOD_Sound_GetLength(sound, 1L);
            } catch (Throwable ignored) {
            }
            String handle = "voice-" + VOICE_SEQ.incrementAndGet();
            VOICES.put(handle, new VoiceHandle(sound, channel, path));
            return handle + "|" + ms;
        } catch (Throwable t) {
            return "error:fmod";
        }
    }

    @LuaMethod
    public static boolean voiceUpdate(String handle, double x, double y, double z, double volume) {
        if (handle == null) {
            return false;
        }
        VoiceHandle h = VOICES.get(handle);
        if (h == null) {
            return false;
        }
        try {
            if (!fmod.javafmod.FMOD_Channel_IsPlaying(h.channel)) {
                stopVoice(handle, h);
                return false;
            }
            fmod.javafmod.FMOD_Channel_Set3DAttributes(h.channel, (float) x, (float) y, (float) (z * 3.0), 0.0F, 0.0F, 0.0F);
            fmod.javafmod.FMOD_Channel_SetVolume(h.channel, (float) clampVolume(volume));
            return true;
        } catch (Throwable t) {
            stopVoice(handle, h);
            return false;
        }
    }

    @LuaMethod
    public static boolean voiceStop(String handle) {
        if (handle == null) {
            return false;
        }
        VoiceHandle h = VOICES.get(handle);
        if (h == null) {
            return false;
        }
        stopVoice(handle, h);
        return true;
    }

    @LuaMethod
    public static boolean voiceStopAll() {
        for (String key : new ArrayList<>(VOICES.keySet())) {
            VoiceHandle h = VOICES.get(key);
            if (h != null) {
                stopVoice(key, h);
            }
        }
        return true;
    }

    private static void putTTS(String id, String value) {
        if (TTS_DONE.size() >= MAX_RESULTS) {
            for (String key : TTS_DONE.keySet()) {
                TTS_DONE.remove(key);
                if (TTS_DONE.size() < MAX_RESULTS) {
                    break;
                }
            }
        }
        TTS_DONE.put(id, value == null ? "0|bad_answer" : value);
    }

    private static void stopVoice(String handle, VoiceHandle h) {
        VOICES.remove(handle);
        try {
            fmod.javafmod.FMOD_Channel_Stop(h.channel);
        } catch (Throwable ignored) {
        }
        try {
            fmod.javafmod.FMOD_Sound_Release(h.sound);
        } catch (Throwable ignored) {
        }
    }

    private static double clampVolume(double volume) {
        if (volume < 0.0) {
            return 0.0;
        }
        if (volume > 2.0) {
            return 2.0;
        }
        return volume;
    }

    private static String ttsCall(String text, double speed, String hostV, String modelV, String voiceV,
            String formatV, String key, int timeout, boolean useCache, String instructions) {
        if (hostV == null || hostV.isEmpty()) {
            return "0|no_host";
        }
        if (modelV == null || modelV.isEmpty()) {
            return "0|no_model";
        }
        String fmt = formatV == null || formatV.isEmpty() ? "mp3" : formatV.toLowerCase(Locale.ROOT);
        String voice = voiceV == null ? "" : voiceV.trim();
        String keyV = key == null ? "" : key.trim();
        String instr = instructions == null ? "" : instructions.trim();
        String cacheKey = sha256(hostV + "|" + modelV + "|" + voice + "|" + fmt + "|" + speed + "|" + instr + "|" + text);
        String storeExt = "pcm".equals(fmt) ? "wav" : fmt;
        File cached = new File(cacheDir(), cacheKey + "." + storeExt);
        if (useCache && cached.isFile() && cached.length() > 0) {
            System.out.println(PREFIX + "voice cache hit " + cached.getName());
            return "1|" + cached.getAbsolutePath();
        }
        try {
            cleanCache();
            String url = hostV;
            while (url.endsWith("/")) {
                url = url.substring(0, url.length() - 1);
            }
            if (!url.endsWith("/audio/speech")) {
                url = url + "/audio/speech";
            }
            HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
            c.setRequestMethod("POST");
            c.setConnectTimeout(timeout * 1000);
            c.setReadTimeout(timeout * 1000);
            c.setDoOutput(true);
            c.setRequestProperty("Content-Type", "application/json");
            if (!keyV.isEmpty()) {
                c.setRequestProperty("Authorization", "Bearer " + keyV);
            }
            StringBuilder body = new StringBuilder(256);
            body.append("{\"model\":\"").append(esc(modelV)).append("\",");
            body.append("\"input\":\"").append(esc(text)).append("\"");
            if (!voice.isEmpty()) {
                body.append(",\"voice\":\"").append(esc(voice)).append("\"");
            }
            if (!instr.isEmpty()) {
                body.append(",\"instructions\":\"").append(esc(instr)).append("\"");
            }
            body.append(",\"response_format\":\"").append(esc(fmt)).append("\"");
            if (speed != 1.0) {
                body.append(",\"speed\":").append(speed);
            }
            body.append("}");
            writeVoiceLastPrompt(url, body.toString(), text);
            byte[] payload = body.toString().getBytes(StandardCharsets.UTF_8);
            try (OutputStream os = c.getOutputStream()) {
                os.write(payload);
            }
            int code = c.getResponseCode();
            if (code < 200 || code >= 300) {
                String resp = readAll(c.getErrorStream());
                return "0|HTTP " + code + ": " + shortErr(resp);
            }
            byte[] audio = readBytes(c.getInputStream());
            if (audio == null || audio.length == 0) {
                return "0|bad_answer";
            }
            File dir = cacheDir();
            if (!dir.isDirectory() && !dir.mkdirs()) {
                return "0|bad_answer";
            }
            String ext;
            if ("pcm".equals(fmt)) {
                if (!isWav(audio)) {
                    audio = wrapPcmWav(audio, 24000, 1, 16);
                }
                ext = "wav";
            } else {
                ext = detectAudioExt(audio, fmt);
            }
            File out = new File(dir, cacheKey + "." + ext);
            File part = new File(dir, cacheKey + "." + ext + ".part");
            try (FileOutputStream fos = new FileOutputStream(part)) {
                fos.write(audio);
            }
            if (out.exists()) {
                out.delete();
            }
            if (!part.renameTo(out)) {
                part.delete();
                return "0|bad_answer";
            }
            System.out.println(PREFIX + "voice cached " + out.getName() + " bytes=" + audio.length);
            return "1|" + out.getAbsolutePath();
        } catch (Exception e) {
            return "0|" + netError(e);
        }
    }

    private static String ttsProbe(String hostV, String modelV, String voiceV, String formatV, String keyV, int timeout) {
        if (hostV == null || hostV.isEmpty()) {
            return "0|no_host";
        }
        if (modelV == null || modelV.isEmpty()) {
            return "0|no_model";
        }
        String fmt = formatV == null || formatV.isEmpty() ? "mp3" : formatV.toLowerCase(Locale.ROOT);
        String voice = voiceV == null ? "" : voiceV.trim();
        String key = keyV == null ? "" : keyV.trim();
        try {
            String url = hostV;
            while (url.endsWith("/")) {
                url = url.substring(0, url.length() - 1);
            }
            if (!url.endsWith("/audio/speech")) {
                url = url + "/audio/speech";
            }
            HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
            c.setRequestMethod("POST");
            c.setConnectTimeout(timeout * 1000);
            c.setReadTimeout(timeout * 1000);
            c.setDoOutput(true);
            c.setRequestProperty("Content-Type", "application/json");
            if (!key.isEmpty()) {
                c.setRequestProperty("Authorization", "Bearer " + key);
            }
            StringBuilder body = new StringBuilder(128);
            body.append("{\"model\":\"").append(esc(modelV)).append("\",");
            body.append("\"input\":\"OK\"");
            if (!voice.isEmpty()) {
                body.append(",\"voice\":\"").append(esc(voice)).append("\"");
            }
            body.append(",\"response_format\":\"").append(esc(fmt)).append("\"}");
            byte[] payload = body.toString().getBytes(StandardCharsets.UTF_8);
            try (OutputStream os = c.getOutputStream()) {
                os.write(payload);
            }
            int code = c.getResponseCode();
            if (code < 200 || code >= 300) {
                String resp = readAll(c.getErrorStream());
                return "0|HTTP " + code + ": " + shortErr(resp);
            }
            byte[] audio = readBytes(c.getInputStream());
            if (audio == null || audio.length == 0) {
                return "0|bad_answer";
            }
            return "1|ok";
        } catch (Exception e) {
            return "0|" + netError(e);
        }
    }

    private static void writeVoiceLastPrompt(String url, String body, String input) {
        try {
            File dir = voiceDir();
            if (!dir.isDirectory() && !dir.mkdirs()) {
                return;
            }
            StringBuilder sb = new StringBuilder(256);
            sb.append("sent ").append(java.time.LocalDateTime.now().toString().replace('T', ' ')).append("\n");
            sb.append("url ").append(url).append("\n");
            sb.append("body ").append(body).append("\n");
            sb.append("input\n").append(input == null ? "" : input).append("\n");
            try (FileOutputStream fos = new FileOutputStream(new File(dir, "lastprompt.txt"))) {
                fos.write(sb.toString().getBytes(StandardCharsets.UTF_8));
            }
        } catch (Exception ignored) {
        }
    }

    private static String listTTSModels(String hostV, String keyV, int timeout, String target, String typeFilter) {
        if ((target == null || target.isEmpty()) && (hostV == null || hostV.isEmpty())) {
            return "0|no_host";
        }
        try {
            String url;
            if (target != null && !target.isEmpty()) {
                url = target;
            } else {
                url = hostV;
                while (url.endsWith("/")) {
                    url = url.substring(0, url.length() - 1);
                }
                if (!url.endsWith("/models")) {
                    url = url + "/models";
                }
            }
            if (!url.startsWith("http://") && !url.startsWith("https://")) {
                return "0|no_host";
            }
            HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
            c.setRequestMethod("GET");
            c.setConnectTimeout(timeout * 1000);
            c.setReadTimeout(timeout * 1000);
            c.setRequestProperty("Accept", "application/json");
            if (keyV != null && !keyV.isEmpty()) {
                c.setRequestProperty("Authorization", "Bearer " + keyV);
            }
            int code = c.getResponseCode();
            InputStream is = (code >= 200 && code < 300) ? c.getInputStream() : c.getErrorStream();
            String resp = readAll(is);
            if (code < 200 || code >= 300) {
                return "0|HTTP " + code + ": " + shortErr(resp);
            }
            String ids = typeFilter != null && !typeFilter.isEmpty()
                    ? extractTypedModelIds(resp, typeFilter)
                    : extractModelIds(resp);
            if (ids == null || ids.isEmpty()) {
                return "0|no models in reply";
            }
            return "1|" + ids;
        } catch (Exception e) {
            return "0|" + netError(e);
        }
    }

    private static String listTTSVoices(String hostV, String modelV, String keyV, int timeout) {
        if (hostV == null || hostV.isEmpty()) {
            return "0|no_host";
        }
        if (modelV == null || modelV.isEmpty()) {
            return "0|no_model";
        }
        try {
            String url = hostV;
            while (url.endsWith("/")) {
                url = url.substring(0, url.length() - 1);
            }
            if (!url.endsWith("/audio/speech/models")) {
                url = url + "/audio/speech/models";
            }
            String modelPath = modelV;
            while (modelPath.startsWith("/")) {
                modelPath = modelPath.substring(1);
            }
            url = url + "/" + modelPath;
            HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
            c.setRequestMethod("GET");
            c.setConnectTimeout(timeout * 1000);
            c.setReadTimeout(timeout * 1000);
            c.setRequestProperty("Accept", "application/json");
            if (keyV != null && !keyV.isEmpty()) {
                c.setRequestProperty("Authorization", "Bearer " + keyV);
            }
            int code = c.getResponseCode();
            InputStream is = (code >= 200 && code < 300) ? c.getInputStream() : c.getErrorStream();
            String resp = readAll(is);
            if (code < 200 || code >= 300) {
                return "0|HTTP " + code + ": " + shortErr(resp);
            }
            String voices = extractVoices(resp);
            if (voices == null || voices.isEmpty()) {
                return "0|no_voices";
            }
            return "1|" + voices;
        } catch (Exception e) {
            return "0|" + netError(e);
        }
    }

    private static String extractTypedModelIds(String json, String typeFilter) {
        if (json == null) {
            return null;
        }
        String wanted = typeFilter == null ? "" : typeFilter.trim();
        int dataKey = json.indexOf("\"data\"");
        int arr = dataKey >= 0 ? json.indexOf('[', dataKey) : -1;
        if (arr < 0) {
            arr = json.indexOf('[');
        }
        if (arr < 0) {
            return "";
        }
        StringBuilder out = new StringBuilder(256);
        int i = arr + 1;
        int n = json.length();
        while (i < n) {
            char c = json.charAt(i);
            if (c == ']') {
                break;
            }
            if (c == '{') {
                int end = objectEnd(json, i);
                if (end < 0) {
                    break;
                }
                String obj = json.substring(i, end + 1);
                String type = jsonString(obj, "type");
                if (wanted.equals(type)) {
                    String id = jsonString(obj, "id");
                    if (id != null && !id.trim().isEmpty()) {
                        if (out.length() > 0) {
                            out.append('\n');
                        }
                        out.append(id.trim());
                    }
                }
                i = end + 1;
                continue;
            }
            i++;
        }
        return out.toString();
    }

    private static String extractVoices(String json) {
        if (json == null) {
            return null;
        }
        Set<String> out = new LinkedHashSet<>();
        int i = 0;
        String needle = "\"voice\"";
        while (i < json.length()) {
            int at = json.indexOf(needle, i);
            if (at < 0) {
                break;
            }
            int j = skipWs(json, at + needle.length());
            if (j < json.length() && json.charAt(j) == ':') {
                int v = skipWs(json, j + 1);
                if (v < json.length() && json.charAt(v) == '{') {
                    int end = objectEnd(json, v);
                    if (end > v) {
                        String slice = json.substring(v, end + 1);
                        collectVoiceValues(slice, out);
                        i = end + 1;
                        continue;
                    }
                } else if (v < json.length() && json.charAt(v) == '[') {
                    int end = arrayEnd(json, v);
                    if (end > v) {
                        List<String> vals = new ArrayList<>();
                        parseStringArray(json, v + 1, end, vals);
                        for (String x : vals) {
                            String t = x.trim();
                            if (!t.isEmpty()) {
                                out.add(t);
                            }
                        }
                        i = end + 1;
                        continue;
                    }
                }
            }
            i = at + needle.length();
        }
        if (out.isEmpty()) {
            return "";
        }
        StringBuilder sb = new StringBuilder();
        for (String x : out) {
            if (sb.length() > 0) {
                sb.append('\n');
            }
            sb.append(x);
        }
        return sb.toString();
    }

    private static void collectVoiceValues(String slice, Set<String> out) {
        int i = 0;
        while (i < slice.length()) {
            int k = slice.indexOf("\"values\"", i);
            if (k < 0) {
                break;
            }
            int colon = slice.indexOf(':', k + 8);
            if (colon < 0) {
                break;
            }
            int j = skipWs(slice, colon + 1);
            if (j < slice.length() && slice.charAt(j) == '[') {
                int end = arrayEnd(slice, j);
                if (end > j) {
                    List<String> vals = new ArrayList<>();
                    parseStringArray(slice, j + 1, end, vals);
                    for (String x : vals) {
                        String t = x.trim();
                        if (!t.isEmpty()) {
                            out.add(t);
                        }
                    }
                    i = end + 1;
                    continue;
                }
            }
            i = k + 8;
        }
    }

    private static void parseStringArray(String s, int start, int end, Collection<String> out) {
        int i = start;
        int limit = Math.min(end, s.length());
        while (i < limit) {
            char c = s.charAt(i);
            if (c == '"') {
                StringBuilder sb = new StringBuilder();
                i = readJsonString(s, i, sb);
                out.add(sb.toString());
                continue;
            }
            i++;
        }
    }

    private static int readJsonString(String s, int quote, StringBuilder sb) {
        int i = quote + 1;
        while (i < s.length()) {
            char ch = s.charAt(i);
            if (ch == '"') {
                return i + 1;
            }
            if (ch == '\\' && i + 1 < s.length()) {
                char next = s.charAt(i + 1);
                i += 2;
                switch (next) {
                    case 'n': sb.append('\n'); break;
                    case 'r': sb.append('\r'); break;
                    case 't': sb.append('\t'); break;
                    case 'b': sb.append('\b'); break;
                    case 'f': sb.append('\f'); break;
                    case 'u':
                        if (i + 4 <= s.length()) {
                            try {
                                sb.append((char) Integer.parseInt(s.substring(i, i + 4), 16));
                                i += 4;
                            } catch (NumberFormatException e) {
                                sb.append('u');
                            }
                        }
                        break;
                    default:
                        sb.append(next);
                        break;
                }
                continue;
            }
            sb.append(ch);
            i++;
        }
        return i;
    }

    private static int skipString(String s, int i) {
        i++;
        while (i < s.length()) {
            char c = s.charAt(i);
            if (c == '\\') {
                i += 2;
                continue;
            }
            if (c == '"') {
                return i + 1;
            }
            i++;
        }
        return i;
    }

    private static int skipWs(String s, int i) {
        while (i < s.length() && Character.isWhitespace(s.charAt(i))) {
            i++;
        }
        return i;
    }

    private static int objectEnd(String s, int start) {
        int depth = 0;
        int i = start;
        while (i < s.length()) {
            char c = s.charAt(i);
            if (c == '"') {
                i = skipString(s, i);
                continue;
            }
            if (c == '{') {
                depth++;
            } else if (c == '}') {
                depth--;
                if (depth == 0) {
                    return i;
                }
            }
            i++;
        }
        return -1;
    }

    private static int arrayEnd(String s, int start) {
        int depth = 0;
        int i = start;
        while (i < s.length()) {
            char c = s.charAt(i);
            if (c == '"') {
                i = skipString(s, i);
                continue;
            }
            if (c == '[') {
                depth++;
            } else if (c == ']') {
                depth--;
                if (depth == 0) {
                    return i;
                }
            }
            i++;
        }
        return -1;
    }

    private static String netError(Exception e) {
        if (e instanceof java.net.SocketTimeoutException) {
            return "timeout";
        }
        if (e instanceof java.net.ConnectException || e instanceof java.net.UnknownHostException
                || e instanceof java.net.NoRouteToHostException) {
            return "offline";
        }
        String msg = e.getMessage();
        return e.getClass().getSimpleName() + (msg == null ? "" : ": " + msg);
    }

    private static boolean isWav(byte[] b) {
        return b.length >= 4 && b[0] == 'R' && b[1] == 'I' && b[2] == 'F' && b[3] == 'F';
    }

    private static byte[] wrapPcmWav(byte[] pcm, int sampleRate, int channels, int bits) {
        int dataLen = pcm.length;
        byte[] out = new byte[44 + dataLen];
        int byteRate = sampleRate * channels * (bits / 8);
        int blockAlign = channels * (bits / 8);
        putAscii(out, 0, "RIFF");
        putIntLE(out, 4, 36 + dataLen);
        putAscii(out, 8, "WAVE");
        putAscii(out, 12, "fmt ");
        putIntLE(out, 16, 16);
        putShortLE(out, 20, 1);
        putShortLE(out, 22, channels);
        putIntLE(out, 24, sampleRate);
        putIntLE(out, 28, byteRate);
        putShortLE(out, 32, blockAlign);
        putShortLE(out, 34, bits);
        putAscii(out, 36, "data");
        putIntLE(out, 40, dataLen);
        System.arraycopy(pcm, 0, out, 44, dataLen);
        return out;
    }

    private static void putAscii(byte[] b, int off, String s) {
        for (int i = 0; i < s.length(); i++) {
            b[off + i] = (byte) s.charAt(i);
        }
    }

    private static void putIntLE(byte[] b, int off, int v) {
        b[off] = (byte) (v & 0xff);
        b[off + 1] = (byte) ((v >>> 8) & 0xff);
        b[off + 2] = (byte) ((v >>> 16) & 0xff);
        b[off + 3] = (byte) ((v >>> 24) & 0xff);
    }

    private static void putShortLE(byte[] b, int off, int v) {
        b[off] = (byte) (v & 0xff);
        b[off + 1] = (byte) ((v >>> 8) & 0xff);
    }

    private static String detectAudioExt(byte[] b, String fallback) {
        if (b.length >= 4) {
            if (b[0] == 'R' && b[1] == 'I' && b[2] == 'F' && b[3] == 'F') {
                return "wav";
            }
            if (b[0] == 'O' && b[1] == 'g' && b[2] == 'g' && b[3] == 'S') {
                return "ogg";
            }
            if (b[0] == 'f' && b[1] == 'L' && b[2] == 'a' && b[3] == 'C') {
                return "flac";
            }
        }
        if (b.length >= 3 && b[0] == 'I' && b[1] == 'D' && b[2] == '3') {
            return "mp3";
        }
        if (b.length >= 2 && (b[0] & 0xff) == 0xff && (b[1] & 0xe0) == 0xe0) {
            return "mp3";
        }
        String fb = fallback == null ? "" : fallback.toLowerCase(Locale.ROOT);
        if (fb.equals("mp3") || fb.equals("wav") || fb.equals("ogg") || fb.equals("flac")) {
            return fb;
        }
        return "mp3";
    }

    private static String sha256(String text) {
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            byte[] digest = md.digest(text.getBytes(StandardCharsets.UTF_8));
            StringBuilder sb = new StringBuilder(digest.length * 2);
            for (byte b : digest) {
                sb.append(String.format("%02x", b & 0xff));
            }
            return sb.toString();
        } catch (Exception e) {
            return Integer.toHexString(text.hashCode());
        }
    }

    private static void cleanCache() {
        File dir = cacheDir();
        File[] files = dir.listFiles();
        if (files == null || files.length == 0) {
            return;
        }
        Set<String> active = new HashSet<>();
        for (VoiceHandle h : VOICES.values()) {
            if (h.path != null) {
                active.add(h.path);
            }
        }
        long now = System.currentTimeMillis();
        int days = ttsCacheDays;
        long maxAge = days > 0 ? days * 24L * 3600L * 1000L : -1L;
        List<File> keep = new ArrayList<>();
        for (File f : files) {
            if (!f.isFile()) {
                continue;
            }
            String p = canonical(f);
            if (active.contains(p)) {
                keep.add(f);
                continue;
            }
            if (maxAge > 0 && now - f.lastModified() > maxAge) {
                f.delete();
                continue;
            }
            keep.add(f);
        }
        if (keep.size() > 200) {
            keep.sort(new Comparator<File>() {
                @Override
                public int compare(File a, File b) {
                    return Long.compare(a.lastModified(), b.lastModified());
                }
            });
            int drop = keep.size() - 200;
            for (int i = 0; i < drop; i++) {
                keep.get(i).delete();
            }
        }
    }

    private static File modStorageDir() {
        try {
            Object fs = Class.forName("zombie.ZomboidFileSystem").getField("instance").get(null);
            if (fs != null) {
                Object dir = fs.getClass().getMethod("getModStorageDir", String.class).invoke(fs, "staywithmellmsupport");
                if (dir != null && !dir.toString().isEmpty()) {
                    return new File(dir.toString());
                }
            }
        } catch (Throwable ignored) {
        }
        return new File(System.getProperty("user.home"), "Zomboid/mod_storage/staywithmellmsupport");
    }

    private static volatile File voiceRoot;

    private static File voiceDir() {
        File root = voiceRoot;
        if (root == null) {
            root = new File(modStorageDir(), "voice");
            voiceRoot = root;
        }
        return root;
    }

    private static File cacheDir() {
        return new File(voiceDir(), "cache");
    }

    private static String canonical(File f) {
        try {
            return f.getCanonicalPath();
        } catch (Exception e) {
            return f.getAbsolutePath();
        }
    }

    private static String extractModelIds(String json) {
        if (json == null) {
            return null;
        }
        String ids = extractStringValues(json, "id");
        if (ids == null || ids.isEmpty()) {
            ids = extractStringValues(json, "name");
        }
        return ids;
    }

    private static String extractStringValues(String json, String key) {
        StringBuilder out = new StringBuilder(512);
        String needle = "\"" + key + "\"";
        int i = 0;
        int count = 0;
        while (count < 500) {
            int at = json.indexOf(needle, i);
            if (at < 0) {
                break;
            }
            int colon = json.indexOf(':', at);
            if (colon < 0) {
                break;
            }
            int q = colon + 1;
            while (q < json.length() && Character.isWhitespace(json.charAt(q))) {
                q++;
            }
            if (q >= json.length() || json.charAt(q) != '"') {
                i = colon + 1;
                continue;
            }
            int end = q + 1;
            StringBuilder sb = new StringBuilder(64);
            while (end < json.length()) {
                char ch = json.charAt(end);
                if (ch == '"') {
                    break;
                }
                if (ch == '\\' && end + 1 < json.length()) {
                    char next = json.charAt(end + 1);
                    end += 2;
                    if (next == 'n') {
                        sb.append('\n');
                    } else if (next == 'r') {
                        sb.append('\r');
                    } else if (next == 't') {
                        sb.append('\t');
                    } else {
                        sb.append(next);
                    }
                    continue;
                }
                sb.append(ch);
                end++;
            }
            String value = sb.toString().trim();
            if (!value.isEmpty()) {
                if (out.length() > 0) {
                    out.append('\n');
                }
                out.append(value);
                count++;
            }
            i = end + 1;
        }
        return out.toString();
    }

    private static String unhex(String hex) {
        if (hex == null || hex.isEmpty()) {
            return "";
        }
        int n = hex.length() / 2;
        byte[] out = new byte[n];
        for (int i = 0; i < n; i++) {
            int hi = Character.digit(hex.charAt(i * 2), 16);
            int lo = Character.digit(hex.charAt(i * 2 + 1), 16);
            if (hi < 0 || lo < 0) {
                return "";
            }
            out[i] = (byte) ((hi << 4) | lo);
        }
        return new String(out, StandardCharsets.UTF_8);
    }

    private static String trim(String v) {
        return v == null ? "" : v.trim();
    }

    private static String readAll(InputStream is) throws Exception {
        if (is == null) {
            return "";
        }
        try (InputStream in = is) {
            ByteArrayOutputStream out = new ByteArrayOutputStream(1024);
            byte[] buf = new byte[4096];
            int n;
            while ((n = in.read(buf)) > 0) {
                out.write(buf, 0, n);
            }
            return new String(out.toByteArray(), StandardCharsets.UTF_8);
        }
    }

    private static byte[] readBytes(InputStream is) throws Exception {
        if (is == null) {
            return new byte[0];
        }
        try (InputStream in = is) {
            ByteArrayOutputStream out = new ByteArrayOutputStream(4096);
            byte[] buf = new byte[8192];
            int n;
            while ((n = in.read(buf)) > 0) {
                out.write(buf, 0, n);
            }
            return out.toByteArray();
        }
    }

    private static String shortErr(String resp) {
        if (resp == null) {
            return "no body";
        }
        String msg = jsonString(resp, "message");
        if (msg != null && !msg.isEmpty()) {
            return msg;
        }
        String one = resp.replace('\r', ' ').replace('\n', ' ').trim();
        return one.length() > 200 ? one.substring(0, 200) + "..." : one;
    }

    /** Finds choices[0].message.content and unescapes it. */
    private static String extractContent(String json) {
        if (json == null) {
            return null;
        }
        int choice = json.indexOf("\"choices\"");
        int from = choice >= 0 ? choice : 0;
        int msg = json.indexOf("\"message\"", from);
        int at = msg >= 0 ? msg : from;
        int key = json.indexOf("\"content\"", at);
        if (key < 0) {
            return null;
        }
        int colon = json.indexOf(':', key);
        if (colon < 0) {
            return null;
        }
        int i = colon + 1;
        while (i < json.length() && Character.isWhitespace(json.charAt(i))) {
            i++;
        }
        if (i >= json.length() || json.charAt(i) != '"') {
            return null;
        }
        i++;
        StringBuilder sb = new StringBuilder(256);
        while (i < json.length()) {
            char ch = json.charAt(i);
            if (ch == '"') {
                return sb.toString();
            }
            if (ch == '\\' && i + 1 < json.length()) {
                char next = json.charAt(i + 1);
                i += 2;
                switch (next) {
                    case 'n': sb.append('\n'); break;
                    case 'r': sb.append('\r'); break;
                    case 't': sb.append('\t'); break;
                    case 'b': sb.append('\b'); break;
                    case 'f': sb.append('\f'); break;
                    case '"': sb.append('"'); break;
                    case '\\': sb.append('\\'); break;
                    case '/': sb.append('/'); break;
                    case 'u':
                        if (i + 4 <= json.length()) {
                            String hex = json.substring(i, i + 4);
                            try {
                                sb.append((char) Integer.parseInt(hex, 16));
                                i += 4;
                            } catch (NumberFormatException e) {
                                sb.append('u');
                            }
                        }
                        break;
                    default:
                        sb.append(next);
                        break;
                }
                continue;
            }
            sb.append(ch);
            i++;
        }
        return null;
    }

    /** Finds a top-level string value for a key, unescaped. */
    private static String jsonString(String json, String key) {
        if (json == null) {
            return null;
        }
        int k = json.indexOf("\"" + key + "\"");
        if (k < 0) {
            return null;
        }
        int colon = json.indexOf(':', k);
        if (colon < 0) {
            return null;
        }
        int i = colon + 1;
        while (i < json.length() && Character.isWhitespace(json.charAt(i))) {
            i++;
        }
        if (i >= json.length() || json.charAt(i) != '"') {
            return null;
        }
        i++;
        StringBuilder sb = new StringBuilder(128);
        while (i < json.length()) {
            char ch = json.charAt(i);
            if (ch == '"') {
                return sb.toString();
            }
            if (ch == '\\' && i + 1 < json.length()) {
                char next = json.charAt(i + 1);
                i += 2;
                if (next == 'n') {
                    sb.append('\n');
                } else if (next == 'r') {
                    sb.append('\r');
                } else if (next == 't') {
                    sb.append('\t');
                } else {
                    sb.append(next);
                }
                continue;
            }
            sb.append(ch);
            i++;
        }
        return sb.toString();
    }

    private static String esc(String text) {
        if (text == null) {
            return "";
        }
        StringBuilder sb = new StringBuilder(text.length() + 16);
        for (int i = 0; i < text.length(); i++) {
            char ch = text.charAt(i);
            switch (ch) {
                case '"': sb.append("\\\""); break;
                case '\\': sb.append("\\\\"); break;
                case '\n': sb.append("\\n"); break;
                case '\r': sb.append("\\r"); break;
                case '\t': sb.append("\\t"); break;
                case '\b': sb.append("\\b"); break;
                case '\f': sb.append("\\f"); break;
                default:
                    if (ch < 0x20) {
                        sb.append(String.format("\\u%04x", (int) ch));
                    } else {
                        sb.append(ch);
                    }
                    break;
            }
        }
        return sb.toString();
    }
}
