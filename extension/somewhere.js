const HOST = "com.rcurio.nen";
/** A multiple of three, so every piece is whole base64. Chrome allows 64 MB in one message. */
const PIECE = 3 * 256 * 1024;
/** Pieces sent before waiting for Somewhere to catch up, so a long video never piles up in memory. */
const PIECES_AHEAD = 16;

export class SaveError extends Error {
  constructor(reason, detail) {
    super(detail ?? reason);
    this.reason = reason;
  }
}

/**
 * Sends one request to Somewhere, with files after it, and waits for the answer. Each file is
 * `{ role, blob }` or `{ role, stream }`, where a stream is a `ReadableStream` of bytes.
 */
export async function ask(message, files = [], timeout) {
  const port = chrome.runtime.connectNative(HOST);
  let caughtUp = null;
  let gone = null;
  const answer = new Promise((resolve, reject) => {
    port.onMessage.addListener((reply) => {
      if (reply?.type === "more") {
        caughtUp?.();
        return;
      }
      resolve(reply);
    });
    port.onDisconnect.addListener(() => {
      const detail = chrome.runtime.lastError?.message ?? "";
      // Not connected, or the app has been deleted since it was.
      const isMissing = /not found|failed to start/i.test(detail);
      const error = new SaveError(isMissing ? "missing" : "library", detail);
      gone?.(error);
      reject(error);
    });
  });
  // Somewhere can go away while a file is still being read, before anything below waits for the answer.
  answer.catch(() => {});

  let count = 0;
  const sendPiece = async (bytes) => {
    count += 1;
    const ack = count % PIECES_AHEAD === 0;
    port.postMessage({ type: "data", base64: base64(bytes), ...(ack ? { ack } : {}) });
    if (!ack) return;
    await new Promise((resolve, reject) => {
      caughtUp = resolve;
      gone = reject;
    });
    caughtUp = gone = null;
  };

  try {
    port.postMessage(message);
    for (const file of files) {
      port.postMessage({ type: "file", role: file.role });
      if (file.blob) {
        for (let start = 0; start < file.blob.size; start += PIECE) {
          await sendPiece(new Uint8Array(await file.blob.slice(start, start + PIECE).arrayBuffer()));
        }
      } else {
        await sendStream(file.stream, sendPiece);
      }
    }
    if (message.type === "save") port.postMessage({ type: "end" });
  } catch (error) {
    // The port closed, and `answer` says why: Chrome can tell us just after the next message fails.
    // Anything else means the file couldn't be read.
    const closed = error instanceof SaveError || (await Promise.race([answer.then(() => true, () => true), wait(500)]));
    if (!closed) {
      port.disconnect();
      throw new SaveError("download", String(error));
    }
  }
  const late = timeout && new Promise((_, reject) => setTimeout(() => reject(new SaveError("library", "No answer")), timeout));
  let reply;
  try {
    reply = await (late ? Promise.race([answer, late]) : answer);
  } finally {
    port.disconnect();
  }
  if (reply.type === "failed") throw new SaveError(reply.reason);
  return reply;
}

const wait = (ms) => new Promise((resolve) => setTimeout(() => resolve(false), ms));

/** Cuts a stream into whole pieces, however the network hands it over. */
async function sendStream(stream, sendPiece) {
  const reader = stream.getReader();
  let held = new Uint8Array(PIECE);
  let filled = 0;
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      let offset = 0;
      while (offset < value.length) {
        const taken = Math.min(PIECE - filled, value.length - offset);
        held.set(value.subarray(offset, offset + taken), filled);
        filled += taken;
        offset += taken;
        if (filled === PIECE) {
          await sendPiece(held);
          held = new Uint8Array(PIECE);
          filled = 0;
        }
      }
    }
    if (filled) await sendPiece(held.subarray(0, filled));
  } finally {
    reader.releaseLock();
  }
}

function base64(bytes) {
  let text = "";
  for (let i = 0; i < bytes.length; i += 0x8000) {
    text += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  }
  return btoa(text);
}
