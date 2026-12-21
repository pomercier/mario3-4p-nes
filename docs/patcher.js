"use strict";

const input = document.querySelector("#rom-file");
const choose = document.querySelector("#choose");
const dropZone = document.querySelector("#drop-zone");
const status = document.querySelector("#status");
const download = document.querySelector("#download");
let busy = false;

async function sha256(bytes) {
  const hash = new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
  return Array.from(hash, (b) => b.toString(16).padStart(2, "0")).join("");
}

function showStatus(message, state = "") {
  status.textContent = message;
  status.dataset.state = state;
}

function hexToBytes(hex) {
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) out[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  return out;
}

function applyIps(src, patch) {
  if (patch.length < 8 || patch[0] !== 0x50 || patch[1] !== 0x41 || patch[2] !== 0x54 || patch[3] !== 0x43 || patch[4] !== 0x48) {
    throw new Error("Invalid IPS patch header.");
  }
  let outLen = src.length;
  let pos = 5;
  // First pass: find final output length
  while (pos + 3 <= patch.length) {
    if (patch[pos] === 0x45 && patch[pos + 1] === 0x4f && patch[pos + 2] === 0x46) break;
    const off = (patch[pos] << 16) | (patch[pos + 1] << 8) | patch[pos + 2];
    const size = (patch[pos + 3] << 8) | patch[pos + 4];
    pos += 5;
    if (size === 0) {
      const rleLen = (patch[pos] << 8) | patch[pos + 1];
      pos += 3;
      if (off + rleLen > outLen) outLen = off + rleLen;
    } else {
      pos += size;
      if (off + size > outLen) outLen = off + size;
    }
  }
  const out = new Uint8Array(outLen);
  out.set(src);
  pos = 5;
  while (pos + 3 <= patch.length) {
    if (patch[pos] === 0x45 && patch[pos + 1] === 0x4f && patch[pos + 2] === 0x46) break;
    const off = (patch[pos] << 16) | (patch[pos + 1] << 8) | patch[pos + 2];
    const size = (patch[pos + 3] << 8) | patch[pos + 4];
    pos += 5;
    if (size === 0) {
      const rleLen = (patch[pos] << 8) | patch[pos + 1];
      const val = patch[pos + 2];
      pos += 3;
      out.fill(val, off, off + rleLen);
    } else {
      out.set(patch.subarray(pos, pos + size), off);
      pos += size;
    }
  }
  return out;
}

async function fetchFile(path, errorMsg) {
  try {
    const res = await fetch(path, { credentials: "omit", redirect: "error", cache: "no-cache" });
    if (res.ok) return res;
  } catch {
    throw new Error(errorMsg);
  }
  throw new Error(errorMsg);
}

async function loadManifest() {
  const res = await fetchFile("./release-manifest.json", "The release manifest is unavailable.");
  return res.json();
}

async function convert(files) {
  if (busy || !files.length || !globalThis.crypto?.subtle) return;
  if (download.hasAttribute("href")) {
    URL.revokeObjectURL(download.href);
    download.removeAttribute("href");
  }
  download.hidden = true;
  if (files.length !== 1) {
    showStatus("Choose one original ROM at a time.", "error");
    return;
  }

  busy = true;
  choose.disabled = true;
  dropZone.setAttribute("aria-busy", "true");
  try {
    showStatus("Verifying original Super Mario Bros. 3 (USA) (Rev 1) ROM…");
    const manifest = await loadManifest();
    const file = files[0];
    if (file.size !== manifest.original.size) {
      showStatus(`Wrong file size (${file.size.toLocaleString()} bytes). Expected ${manifest.original.size.toLocaleString()} bytes (Super Mario Bros. 3 USA Rev 1).`, "error");
      return;
    }
    const raw = new Uint8Array(await file.arrayBuffer());
    const hash = await sha256(raw);
    const bodyHash = await sha256(raw.subarray(16));

    let baseRom = raw;
    if (hash === manifest.original.sha256_nes2) {
      // Exact NES 2.0 Rev 1 match
    } else if (hash === manifest.original.sha256_ines1 || bodyHash === manifest.original.sha256_headerless) {
      // Exact Rev 1 PRG+CHR with iNES 1.0 header — normalize 16-byte header to NES 2.0 base
      baseRom = new Uint8Array(raw);
      baseRom.set(hexToBytes(manifest.original.nes2_header_hex), 0);
    } else {
      showStatus("Incompatible ROM. Provide an unmodified Super Mario Bros. 3 (USA) (Rev 1) ROM matching the listed SHA-256.", "error");
      return;
    }

    showStatus("Loading verified IPS patch…");
    const patchRes = await fetchFile(`./${manifest.patch_ips.name}`, "The public patch file is unavailable.");
    const patchBytes = new Uint8Array(await patchRes.arrayBuffer());
    if (patchBytes.length !== manifest.patch_ips.size || await sha256(patchBytes) !== manifest.patch_ips.sha256) {
      throw new Error("The patch failed its SHA-256 integrity check.");
    }

    showStatus("Applying patch locally in browser…");
    const output = applyIps(baseRom, patchBytes);
    if (output.length !== manifest.output.size || await sha256(output) !== manifest.output.sha256) {
      throw new Error("The patched ROM failed its SHA-256 verification.");
    }

    download.href = URL.createObjectURL(new Blob([output], { type: "application/octet-stream" }));
    download.download = manifest.output.name;
    download.hidden = false;
    showStatus("Super Mario Bros. 3 - 4 Players.nes verified and ready to download.", "success");
  } catch (err) {
    showStatus(`Patch failed: ${err.message}`, "error");
  } finally {
    busy = false;
    choose.disabled = false;
    dropZone.removeAttribute("aria-busy");
  }
}

if (globalThis.crypto?.subtle) {
  choose.disabled = false;
  choose.addEventListener("click", () => input.click());
  input.addEventListener("change", () => {
    void convert(Array.from(input.files));
    input.value = "";
  });
} else {
  showStatus("Open this patcher over HTTPS or localhost to verify and patch your ROM.", "error");
}

for (const ev of ["dragenter", "dragover", "dragleave", "drop"]) {
  dropZone.addEventListener(ev, (event) => {
    event.preventDefault();
    dropZone.classList.toggle("dragging", ev === "dragenter" || ev === "dragover");
    if (ev === "drop") void convert(event.dataTransfer.files);
  });
}
