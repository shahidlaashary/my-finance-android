import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { defineSecret } from "firebase-functions/params";

const db = getFirestore();
const aceStepBaseUrl = defineSecret("ACE_STEP_BASE_URL");
const aceStepApiKey = defineSecret("ACE_STEP_API_KEY");

type SongInput = {
  title?: unknown;
  prompt?: unknown;
  lyrics?: unknown;
  genre?: unknown;
  language?: unknown;
  mood?: unknown;
  durationSeconds?: unknown;
  instrumental?: unknown;
  modelKey?: unknown;
  excludedStyles?: unknown;
  voiceDescription?: unknown;
};

function requiredUid(uid: string | undefined): string {
  if (!uid) throw new HttpsError("unauthenticated", "Sign in before generating music.");
  return uid;
}

function boundedText(value: unknown, name: string, max: number): string {
  if (typeof value !== "string" || value.length > max) {
    throw new HttpsError("invalid-argument", `Invalid ${name}.`);
  }
  return value.trim();
}

function engineBaseUrl(): URL {
  const raw = aceStepBaseUrl.value().trim();
  let base: URL;
  try {
    base = new URL(raw);
  } catch {
    throw new HttpsError("failed-precondition", "Self-hosted ACE-Step engine URL is not configured.");
  }
  if (base.protocol !== "https:") {
    throw new HttpsError("failed-precondition", "ACE-Step engine must be exposed over HTTPS.");
  }
  return base;
}

function endpoint(path: string): string {
  const base = engineBaseUrl();
  return new URL(path, base.toString().replace(/\/+$/, "") + "/").toString();
}

function headers(json = true): Record<string, string> {
  const result: Record<string, string> = {};
  if (json) result["Content-Type"] = "application/json";
  const key = aceStepApiKey.value();
  if (key) result.Authorization = `Bearer ${key}`;
  return result;
}

async function providerJson(url: string, init?: RequestInit): Promise<any> {
  const response = await fetch(url, {
    ...init,
    headers: { ...headers(), ...(init?.headers as Record<string, string> | undefined) },
    signal: AbortSignal.timeout(25_000),
  });
  if (!response.ok) throw new HttpsError("unavailable", `Music engine returned HTTP ${response.status}.`);
  const payload = await response.json() as { data?: unknown; code?: number; error?: string | null };
  if (payload.code && payload.code !== 200) {
    throw new HttpsError("unavailable", payload.error || "Music engine rejected the request.");
  }
  return payload.data;
}

/** Starts a job on the self-hosted, MIT-licensed ACE-Step 1.5 engine. */
export const createAiMusicGeneration = onCall(
  { region: "us-central1", timeoutSeconds: 35, memory: "256MiB", secrets: [aceStepBaseUrl, aceStepApiKey] },
  async (request) => {
    const uid = requiredUid(request.auth?.uid);
    const input = (request.data ?? {}) as SongInput;
    const title = boundedText(input.title, "title", 120);
    const prompt = boundedText(input.prompt, "prompt", 4000);
    const lyrics = boundedText(input.lyrics, "lyrics", 12000);
    const genre = boundedText(input.genre, "genre", 80);
    const language = boundedText(input.language, "language", 40);
    const mood = boundedText(input.mood, "mood", 80);
    const excluded = boundedText(input.excludedStyles ?? "", "excluded styles", 1000);
    const voiceDescription = boundedText(input.voiceDescription ?? "", "voice description", 500);
    const duration = Number(input.durationSeconds);
    const instrumental = input.instrumental === true;
    const allowedModels = new Set(["acestep-v15-turbo", "acestep-v15-sft", "acestep-v15-base"]);
    const modelKey = typeof input.modelKey === "string" && allowedModels.has(input.modelKey)
      ? input.modelKey
      : "acestep-v15-turbo";

    if (!title || (!prompt && !lyrics) || !genre || !language || !mood ||
        !Number.isInteger(duration) || duration < 15 || duration > 480) {
      throw new HttpsError("invalid-argument", "Song details or duration are invalid.");
    }

    const style = [
      prompt,
      `Genre: ${genre}. Language: ${language}. Mood: ${mood}.`,
      voiceDescription ? `Original vocal direction: ${voiceDescription}.` : "",
      excluded ? `Avoid these styles: ${excluded}.` : "",
      instrumental ? "Instrumental only. Do not generate singing or vocals." : "",
      "Create an original composition. Do not imitate a named artist or reproduce a known song.",
    ].filter(Boolean).join(" ");

    const languageCodes: Record<string, string> = {
      Saraiki: "ur",
      Urdu: "ur",
      Punjabi: "pa",
      English: "en",
      Arabic: "ar",
    };
    const providerTask = await providerJson(endpoint("/release_task"), {
      method: "POST",
      body: JSON.stringify({
        prompt: style,
        lyrics: instrumental ? "" : lyrics,
        audio_duration: duration,
        vocal_language: languageCodes[language] ?? "ur",
        model: modelKey,
        thinking: true,
        use_format: true,
        task_type: "text2music",
      }),
    });

    const taskId = providerTask?.task_id;
    if (typeof taskId !== "string" || !taskId) {
      throw new HttpsError("unavailable", "Music engine did not return a task ID.");
    }

    const jobRef = db.collection("installations").doc(uid).collection("aiMusicJobs").doc();
    await jobRef.set({
      ownerUid: uid,
      title,
      provider: "ace-step-1.5",
      providerModel: modelKey,
      providerTaskId: taskId,
      status: "queued",
      progress: 0,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
    return { jobId: jobRef.id, provider: "ace-step-1.5", model: modelKey, status: "queued" };
  },
);

/** Polls the provider and securely copies completed audio into the user's Firebase Storage area. */
export const getAiMusicGenerationStatus = onCall(
  { region: "us-central1", timeoutSeconds: 60, memory: "512MiB", secrets: [aceStepBaseUrl, aceStepApiKey] },
  async (request) => {
    const uid = requiredUid(request.auth?.uid);
    const jobId = boundedText(request.data?.jobId, "job ID", 128);
    const jobRef = db.collection("installations").doc(uid).collection("aiMusicJobs").doc(jobId);
    const job = await jobRef.get();
    if (!job.exists || job.get("ownerUid") !== uid) {
      throw new HttpsError("not-found", "Generation job was not found.");
    }
    if (job.get("status") === "completed" && job.get("audioUrl")) {
      return { status: "completed", progress: 100, audioUrl: job.get("audioUrl"), fileName: job.get("fileName") };
    }
    if (job.get("status") === "failed") {
      return { status: "failed", error: job.get("errorMessage") ?? "Generation failed." };
    }

    const data = await providerJson(endpoint("/query_result"), {
      method: "POST",
      body: JSON.stringify({ task_id_list: [job.get("providerTaskId")] }),
    });
    const tasks = Array.isArray(data) ? data : [];
    const task = tasks.find((item: any) => item?.task_id === job.get("providerTaskId"));
    if (!task) return { status: "running", progress: 10 };

    if (task.status === 0) {
      await jobRef.update({ status: "running", progress: 35, updatedAt: FieldValue.serverTimestamp() });
      return { status: "running", progress: 35 };
    }
    if (task.status !== 1) {
      await jobRef.update({ status: "failed", errorMessage: "ACE-Step could not complete this generation.", updatedAt: FieldValue.serverTimestamp() });
      return { status: "failed", error: "ACE-Step could not complete this generation." };
    }

    let result: any[] = [];
    try {
      result = typeof task.result === "string" ? JSON.parse(task.result) : task.result;
    } catch {
      throw new HttpsError("data-loss", "Music engine returned an unreadable audio result.");
    }
    const audioPath = result?.[0]?.file;
    if (typeof audioPath !== "string" || !audioPath) {
      throw new HttpsError("data-loss", "Music engine completed without an audio file.");
    }

    const baseUrl = engineBaseUrl();
    const audioUrl = new URL(audioPath, baseUrl.toString().replace(/\/+$/, "") + "/");
    if (audioUrl.origin !== baseUrl.origin || !audioUrl.pathname.startsWith("/v1/audio")) {
      throw new HttpsError("permission-denied", "ACE-Step returned an unexpected audio URL.");
    }
    const audioResponse = await fetch(audioUrl, {
      headers: headers(false),
      signal: AbortSignal.timeout(55_000),
    });
    if (!audioResponse.ok) throw new HttpsError("unavailable", "Could not retrieve the generated audio master.");
    const bytes = Buffer.from(await audioResponse.arrayBuffer());
    if (!bytes.length || bytes.length > 250 * 1024 * 1024) {
      throw new HttpsError("resource-exhausted", "Generated audio file is empty or exceeds the 250 MB limit.");
    }

    const remotePath = audioUrl.searchParams.get("path") ?? audioPath;
    const extensionMatch = remotePath.match(/\.(wav|mp3|m4a|flac|aac|ogg)(?:$|[?#])/i);
    const extension = extensionMatch?.[1]?.toLowerCase() ?? "mp3";
    const contentTypes: Record<string, string> = {
      wav: "audio/wav", mp3: "audio/mpeg", m4a: "audio/mp4",
      flac: "audio/flac", aac: "audio/aac", ogg: "audio/ogg",
    };
    const bucket = getStorage().bucket();
    const storagePath = `ai-music/${uid}/${jobId}.${extension}`;
    const file = bucket.file(storagePath);
    await file.save(bytes, {
      resumable: false,
      metadata: { contentType: contentTypes[extension], metadata: { ownerUid: uid, provider: "ace-step-1.5" } },
    });
    const [signedUrl] = await file.getSignedUrl({ action: "read", expires: Date.now() + 60 * 60 * 1000 });
    const fileName = `${job.get("title") || "AI Music"}.${extension}`;
    await jobRef.update({
      status: "completed",
      progress: 100,
      storagePath,
      audioUrl: signedUrl,
      fileName,
      updatedAt: FieldValue.serverTimestamp(),
    });
    return { status: "completed", progress: 100, audioUrl: signedUrl, fileName };
  },
);
