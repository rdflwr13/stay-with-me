package swmllm.support;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import me.zed_0xff.zombie_buddy.Exposer;
import se.krka.kahlua.integration.annotations.LuaMethod;

/**
 * OpenAI-compatible chat transport for Stay With Me.
 *
 * Lua owns every file (the bridge in.txt/out.txt/chat.txt/results.txt); this class owns
 * only the HTTP call. The API key never leaves this process except in the Authorization
 * header, and is never logged.
 *
 * Contract:
 *   configure(provider, host, model, key, timeoutSec)
 *   request(system, user, maxTokens, temperature) -> id
 *   poll() -> "id|ok|text" or nil, one result per call
 *   cancel(id)
 *   available() -> boolean
 *   test() -> id (prefixed "test-")
 *   models() -> id (prefixed "models-")
 */
@Exposer.LuaClass(name = "LLM")
public final class LLM {
    private static final String PREFIX = "[SWM LLM] ";
    private static final int MAX_RESULTS = 32;

    private static volatile String host = "";
    private static volatile String model = "";
    private static volatile String apiKey = "";
    private static volatile int timeoutSec = 30;

    private static final ExecutorService POOL = Executors.newFixedThreadPool(2);
    private static final Map<String, String> DONE = new ConcurrentHashMap<>();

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
            String reasoningLevel, String reasoningDialect) {
        String id = UUID.randomUUID().toString();
        final String sys = system == null ? "" : system;
        final String usr = user == null ? "" : user;
        final int tokens = (int) maxTokens;
        final double temp = temperature;
        final String level = reasoningLevel;
        final String dialect = reasoningDialect;
        POOL.submit(new Runnable() {
            @Override
            public void run() {
                put(id, call(sys, usr, tokens, temp, level, dialect));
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
            String reasoningLevel, String reasoningDialect) {
        String id = UUID.randomUUID().toString();
        final String body = packed == null ? "" : packed;
        final int tokens = (int) maxTokens;
        final double temp = temperature;
        final String level = reasoningLevel;
        final String dialect = reasoningDialect;
        POOL.submit(new Runnable() {
            @Override
            public void run() {
                put(id, callPacked(body, tokens, temp, level, dialect));
            }
        });
        return id;
    }

    @LuaMethod
    public static String test(String reasoningLevel, String reasoningDialect) {
        String id = "test-" + UUID.randomUUID().toString();
        final String level = reasoningLevel;
        final String dialect = reasoningDialect;
        final int tokens = reasoningActive(level, dialect) ? 64 : 8;
        POOL.submit(new Runnable() {
            @Override
            public void run() {
                put(id, call("You are a connection test.", "Reply with the single word OK.", tokens, 0.0, level, dialect));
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
            String reasoningLevel, String reasoningDialect) {
        int tokens = maxTokens > 0 ? maxTokens : 120;
        String level = normalize(reasoningLevel);
        String dialect = normalize(reasoningDialect);
        boolean active = reasoningActive(level, dialect);
        if (active && dialect.equals("openai")) {
            body.append("\"max_completion_tokens\":").append(tokens);
            body.append(",\"reasoning_effort\":\"").append(esc(level)).append("\"");
        } else if (active && dialect.equals("openrouter")) {
            body.append("\"max_tokens\":").append(tokens);
            body.append(",\"temperature\":").append(temperature);
            body.append(",\"reasoning\":{\"effort\":\"").append(esc(level)).append("\"}");
        } else if (active && dialect.equals("effort")) {
            body.append("\"max_tokens\":").append(tokens);
            body.append(",\"temperature\":").append(temperature);
            body.append(",\"reasoning_effort\":\"").append(esc(level)).append("\"");
        } else {
            body.append("\"max_tokens\":").append(tokens);
            body.append(",\"temperature\":").append(temperature);
        }
    }

    private static String call(String system, String user, int maxTokens, double temperature,
            String reasoningLevel, String reasoningDialect) {
        StringBuilder body = new StringBuilder(256);
        body.append("{\"model\":\"").append(esc(model)).append("\",\"messages\":[");
        body.append("{\"role\":\"system\",\"content\":\"").append(esc(system)).append("\"},");
        body.append("{\"role\":\"user\",\"content\":\"").append(esc(user)).append("\"}],");
        appendOptions(body, maxTokens, temperature, reasoningLevel, reasoningDialect);
        body.append("}");
        return post(body.toString());
    }

    private static String callPacked(String packed, int maxTokens, double temperature,
            String reasoningLevel, String reasoningDialect) {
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
        appendOptions(body, maxTokens, temperature, reasoningLevel, reasoningDialect);
        body.append("}");
        return post(body.toString());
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
