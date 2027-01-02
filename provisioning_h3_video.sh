#!/bin/bash
# =============================================================================
# ComfyUI provisioning script for Vast.ai (vastai/comfy template)
# Workflows:  [OBVPM]      obvpm Timeline  (h3_obvpm_timeline_r2v_v0_1_4)
#             [SEEDHUNTER] Seed Hunter v3.5 (H3_Seed_Hunter_v3_5 - FoxFurEssence)
#             [MOTION]     H3 Motion Context v0.9 (H3-Motion-Context_v0_9_fl2va)
#             [BOTH]       needed by more than one workflow
#
# Template environment variables:
#   CIVITAI_TOKEN   - required for Civitai downloads (LoRAs / models below)
#   HF_TOKEN        - optional (only needed for gated/private HF repos)
#   CIVITAI_HOST    - optional, defaults to civitai.red (use civitai.com if needed)
#   COMFYUI_VERSION - optional: latest (default) | a release tag such as v0.47.0 | skip
#                     Seed Hunter v3.5 was saved with ComfyUI core 0.47.0, and the
#                     template image ships v0.43.0, so the script updates ComfyUI first.
#   MAX_PARALLEL    - optional, number of parallel downloads (default 4)
#   PROGRESS_INTERVAL - optional, seconds between download status lines (default 30)
#
# Plan for roughly 100 GB of disk (all active model entries below).
# Re-runs are cheap: existing files are skipped.
# Log: /workspace/provision.log
# =============================================================================
set -uo pipefail

SCRIPT_VERSION="2026-12-07a (download speed display, ComfyUI package guard)"

mkdir -p /workspace
exec > >(tee -a /workspace/provision.log) 2>&1
echo "=== Provisioning (H3 Video) started: $(date) ==="
echo "script version: $SCRIPT_VERSION"

COMFY="/workspace/ComfyUI"
CIVITAI_HOST="${CIVITAI_HOST:-civitai.red}"
COMFYUI_VERSION="${COMFYUI_VERSION:-latest}"
MAX_PARALLEL="${MAX_PARALLEL:-4}"
PROGRESS_INTERVAL="${PROGRESS_INTERVAL:-30}"
STATE_DIR="/workspace/.provision"
mkdir -p "$STATE_DIR"
FAIL_FILE="$STATE_DIR/failed.$$"
: > "$FAIL_FILE"

# Use the ComfyUI venv if the template provides one
if [ -f /venv/main/bin/activate ]; then
    # shellcheck disable=SC1091
    source /venv/main/bin/activate
fi

# ---------------------------------------------------------------------------
# Hugging Face files
# Format: "target dir below models/|url|optional filename to save as"
# Comment out (#) what you don't need, or swap entries to try other checkpoints.
# ---------------------------------------------------------------------------

COMFY_ORG="https://huggingface.co/Comfy-Org/MiniMax-H3/resolve/main"
KIJAI_EXP="https://huggingface.co/Kijai/MiniMax-H3-experimental/resolve/main"
LBH_UPSCALER="https://huggingface.co/LBH-123-AI/Minimax_h3_latent_Upscaler/resolve/main"

HF_FILES=(
    # ---- diffusion models ---------------------------------------------------
	
	# INSTALL COMMAND: wget -P /workspace/ComfyUI/models/diffusion_models https://huggingface.co/sandpies/cleantie-v2Sing-hybrid/resolve/main/v2/Handtie-V2-NsfwPLUS/handtie_v2_nsfwplus_turbo_w4w6_compact.safetensors
	
	# PRISM-DMAD-PDMD, use Euler/beta57, 12/3 Shift
    #"diffusion_models|https://huggingface.co/OliviaRossi/Minimax-h3_Singularity-x-10Eros-Max_PRISM/resolve/main/PRISM_DMAD_PDMD_int8.safetensors"
 
	# TriPrism Turbofusion, use LCM/beta57
    #"diffusion_models|https://huggingface.co/OliviaRossi/Minimax-H3-Sulphur3-10Erosmax-SingularityV2-TriPrism-TurboFusion/resolve/main/Sulphur3_10ErosMax_SingularityV2_TriPRISM_TurboFusion_realism_int8_convrot.safetensors"

	# HandTie, use LCM/beta57
	#"diffusion_models|https://huggingface.co/sandpies/cleantie-v2Sing-hybrid/resolve/main/v2/Handtie-V2-NsfwPLUS/handtie_v2_nsfwplus_turbo_int8_minmaxxed.safetensors"
    "diffusion_models|https://huggingface.co/sandpies/cleantie-v2Sing-hybrid/resolve/main/v2/Handtie-V2-NsfwPLUS/handtie_v2_nsfwplus_turbo_w4w6_compact.safetensors"

    # ---- text encoder -------------------------------------------------------
    "text_encoders|${COMFY_ORG}/text_encoders/qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors"

    # ---- VAEs ---------------------------------------------------------------
    "vae|${COMFY_ORG}/vae/minimax_h3_audio_vae_fp32.safetensors"
    "vae|${KIJAI_EXP}/minimax_h3_video_vae_int8_convrot.safetensors"
	# alternative video VAE, potentially better quality: https://huggingface.co/Kijai/MiniMax-H3-experimental/blob/main/minimax_h3_mt_video_vae_int8_convrot.safetensors
    # default, larger VAE: "vae|${COMFY_ORG}/vae/minimax_h3_video_vae_fp16.safetensors"

    # ---- latent upscaler ----------------------------------------------------
    # [BOTH] 3D latent upscaler (Seed Hunter: Latent Upscale Model Loader, obvpm: H3 Latent Upscaler 3D)
    #"latent_upscale_models|${LBH_UPSCALER}/minimax_h3_latent_upscaler_3d_conv_v1/minimax_h3_latent_upscaler_3d_conv_v1_fp16.safetensors"
   
	# [CLAUDE WF] Steppe
    "latent_upscale_models|https://huggingface.co/TensorForger/Steppe-H3-Video/resolve/main/steppe_h3_video_259M_4step.safetensors"

	# [DASIWA]
	#"latent_upscale_models|https://huggingface.co/LBH-123-AI/Minimax_h3_latent_Upscaler/resolve/main/minimax_h3_latent_upscaler_2d_conv_v1/minimax_h3_latent_upscaler_2d_conv_v1_fp16.safetensors"
	# ---- DaSiWa: Frame-Interpolation und Bild-Upscaler (beide standardmäßig aus)
	#"frame_interpolation|https://huggingface.co/Comfy-Org/Frame-Interpolation/resolve/main/frame_interpolation/rife_v4.26.safetensors"
	#"upscale_models|https://huggingface.co/Kim2091/2x-AnimeSharpV4/resolve/main/2x-AnimeSharpV4_RCAN.safetensors"

    # ---- live preview decoder -----------------------------------------------
    # [SEEDHUNTER] TAE for the "Model Preview Override" node (cleaner previews)
    "vae_approx|https://huggingface.co/Kijai/MiniMax-H3-TAE/resolve/main/vae_approx/taeh3.safetensors"

    # ---- turbo / distillation LoRAs -----------------------------------------
    #"loras/h3|https://huggingface.co/drbaph/MiniMax-H3-Turbo-Lora-ComfyUI/resolve/main/minimax_h3_turbo_v4_step600_ema_pruned_comfyui.safetensors"

    # ---- H3 Motion Context v0.9 ---------------------------------------------
    #"latent_upscale_models|${LBH_UPSCALER}/minimax_h3_latent_upscaler_3d_conv_v1/minimax_h3_latent_upscaler_3d_conv_v1_bf16.safetensors"
    #"frame_interpolation|https://huggingface.co/Comfy-Org/Frame-Interpolation/resolve/main/frame_interpolation/rife_v4.26_heavy.safetensors"
    #"loras/MiniMax H3|https://huggingface.co/Alissonerdx/Minimax-H3-ComfyUI/resolve/main/loras/minimax_h3_lms_v1.0_r64.safetensors"

    #"loras|https://huggingface.co/prithivMLmods/MiniMax-H3-Facial-Realism-CloseUp/resolve/main/minimax-h3-facial-realism-closeup-cp2000.safetensors"

)

# ---------------------------------------------------------------------------
# Civitai LoRAs  ->  models/loras
# Format: "name|version ID"   (the number after ?modelVersionId= in the URL)
# ---------------------------------------------------------------------------
CIVITAI_LORAS=(
    # sample: https://civitai.red/models/1234567/example-h3-lora?modelVersionId=7654321
    #"[MMH3] Mystic XXX|3416478"
	#"HMPussy - Pussy/Anus LoRA for MiniMax H3|3436891"	
	#"Realism Slider|3421124"
	"Better Human Motion|3256084" # 0.4 - 0.8
	"Natural Facial Motion|3505618" # 0.8
	"Minimax - Cumshot|3290361"
	"CUM : The LG Cum Slider (H3)|3382694"
	"HMPenis - Penis/Cock LoRA for MiniMax H3|3247473" # 0.6 – 0.9
)

# ---------------------------------------------------------------------------
# Civitai model FILES that go into another folder (e.g. diffusion models)
# Format: "name|version ID|target dir below models/|regex that picks the file"
# A version can hold several files (e.g. int8 + bf16); the regex is matched against
# the file names (case-insensitive) and the first match is downloaded.
# ---------------------------------------------------------------------------
CIVITAI_MODELS=(
    # sample: https://civitai.red/models/1234567/example-h3-finetune?modelVersionId=7654321
    #"Example H3 finetune (int8)|7654321|diffusion_models|int8"
)

# ---------------------------------------------------------------------------
# Custom nodes
# ---------------------------------------------------------------------------
CUSTOM_NODES=(
    # [BOTH]
    "https://github.com/kijai/ComfyUI-KJNodes"
    "https://github.com/rgthree/rgthree-comfy"
    "https://github.com/ClownsharkBatwing/RES4LYF"	
	
    # [MOTION CONTEXT FL2VA]
	#"https://github.com/NikoDemon80/ComfyUI-H3-Motion-Context"
	#"https://github.com/NikoDemon80/ComfyUI-Image-Oasis"
	#"https://github.com/PGCRT/CRT-Nodes"
	#"https://github.com/bbaudio-2025/Comfyui-MMH3-UltimateUpscale"	
    # [MOTION, optional] Geiru Context Suite (only for the optional Geiru Motion Context Adapter node)
    #"https://github.com/roycho87/geiru_context_suite"
	
    # [OBVPM]
    #"https://github.com/chanon/comfyui-obvpm-timeline"
    #"https://github.com/chanon/comfyui-obvpm"
    #"https://github.com/LBH-123-AI/Comfyui_Minimax_h3_latent_Upscaler"
    #"https://github.com/Larryvrh/ComfyUI-MiniMax-H3-Turbo"
    #"https://github.com/xmarre/ComfyUI-Spectrum-MiniMax-H3"
    # NOT kat3ri/ComfyUI-MiniMax-H3-Extend: the obvpm workflow's compatibility check
    # rejects it (it replaces H3's conditioning and breaks the timeline's extends).

    # [SEEDHUNTER]
    #"https://github.com/pixaroma/ComfyUI-Pixaroma"
    #"https://github.com/Kosinkadink/ComfyUI-VideoHelperSuite"
    #"https://github.com/ethanfel/ComfyUI-H3-Prompt-IDE"
    #"https://github.com/Luisacaotica/ComfyUI-MiniMaxH3Mod"
	#"https://github.com/yolain/ComfyUI-Easy-Use"	
    #"https://github.com/Adudeguyman/ComfyUI-Fantastic-MiniMaxH3-PromptBuilder"
    #"https://github.com/igorls/comfyui-h3-editor"
    #"https://github.com/matlowai/ComfyUI-MAINodes"
    #"https://github.com/tazmannner/ComfyUI-H3-AnimeCadence"
    #"https://github.com/GACLove/ComfyUI-VFI"
    "https://github.com/Comfy-Org/Nvidia_RTX_Nodes_ComfyUI"

	# [DASIWA]
	#"https://github.com/darksidewalker/ComfyUI-DaSiWa-Nodes"
	#"https://github.com/city96/ComfyUI-GGUF"

    # [CLAUDE WF]
	"https://github.com/TensorForger/ComfyUI-Steppe"	
	"https://github.com/rwstg/ComfyUI-AI-Prompt-Editor"
	
	# [LOOPING]
	"https://github.com/darkshark9/ComfyUI-H3-Circular-Loop"
)

# Packs that are cloned but whose requirements.txt is NOT installed.
# CRT-Nodes is a huge utility suite (audio, ultralytics, ...); the workflow only needs
# its "Fancy Timer" node, and optional nodes of the pack disable themselves without their libraries.
NODES_WITHOUT_REQUIREMENTS=(
    "CRT-Nodes"
)

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

pip_install_requirements() {
    local req="$1"
    if command -v uv >/dev/null 2>&1; then
        uv pip install -q -r "$req"
    else
        pip install -q -r "$req"
    fi
}

download_hf() {
    local subdir="$1" url="$2" outname="${3:-}"
    local dir="$COMFY/models/$subdir"
    local file="${outname:-${url##*/}}"; file="${file%%\?*}"
    mkdir -p "$dir"

    if [ -s "$dir/$file" ]; then
        echo "[skip] $subdir/$file already exists"
        return 0
    fi

    echo "[hf] downloading $subdir/$file"
    local auth=()
    [ -n "${HF_TOKEN:-}" ] && auth=(-H "Authorization: Bearer $HF_TOKEN")

    if curl -fsSL --retry 3 --retry-delay 5 "${auth[@]}" -o "$dir/$file.part" "$url"; then
        mv "$dir/$file.part" "$dir/$file"
        echo "[ok]   $subdir/$file"
    else
        rm -f "$dir/$file.part"
        echo "[FAIL] $subdir/$file ($url)"
        return 1
    fi
}

download_civitai_lora() {
    local name="$1" version_id="$2"
    local dir="$COMFY/models/loras"
    local marker="$STATE_DIR/civitai_${version_id}.done"
    mkdir -p "$dir"

    if [ -f "$marker" ]; then
        echo "[skip] LoRA '$name' ($version_id) already downloaded"
        return 0
    fi
    if [ -z "${CIVITAI_TOKEN:-}" ]; then
        echo "[FAIL] LoRA '$name': CIVITAI_TOKEN is not set"
        return 1
    fi

    echo "[civitai] downloading '$name' (version $version_id)"
    local tmp
    tmp="$(mktemp -d "$STATE_DIR/dl.XXXXXX")"

    # The real filename comes from the Content-Disposition header (-J)
    if (cd "$tmp" && curl -fsSL -J -O --retry 3 --retry-delay 5 \
            "https://${CIVITAI_HOST}/api/download/models/${version_id}?token=${CIVITAI_TOKEN}") \
        && [ -n "$(ls -A "$tmp")" ]; then
        mv "$tmp"/* "$dir"/
        touch "$marker"
        echo "[ok]   LoRA '$name'"
        rmdir "$tmp" 2>/dev/null || true
    else
        echo "[FAIL] LoRA '$name' (version $version_id)"
        rm -rf "$tmp"
        return 1
    fi
}

download_civitai_model() {
    local name="$1" version_id="$2" subdir="$3" pattern="$4"
    local dir="$COMFY/models/$subdir"
    local key; key="$(printf '%s' "$pattern" | tr -c 'A-Za-z0-9' '_')"
    local marker="$STATE_DIR/civitai_${version_id}_${subdir//\//_}_${key}.done"
    mkdir -p "$dir"

    if [ -f "$marker" ]; then
        echo "[skip] '$name' ($version_id) already downloaded"
        return 0
    fi
    if [ -z "${CIVITAI_TOKEN:-}" ]; then
        echo "[FAIL] '$name': CIVITAI_TOKEN is not set"
        return 1
    fi

    # Ask the API which files the version contains and pick the one we want
    local meta picked file url
    meta="$(curl -fsSL --retry 3 --retry-delay 5 \
        -H "Authorization: Bearer ${CIVITAI_TOKEN}" \
        "https://${CIVITAI_HOST}/api/v1/model-versions/${version_id}")" \
        || { echo "[FAIL] '$name': could not read version $version_id from the Civitai API"; return 1; }

    picked="$(printf '%s' "$meta" | python3 -c '
import sys, json, re
pat = re.compile(sys.argv[1], re.I)
files = json.load(sys.stdin).get("files", [])
def hay(f):
    meta = f.get("metadata") or {}
    return f.get("name", "") + " " + " ".join(str(v) for v in meta.values())
cands = [f for f in files if pat.search(hay(f))]
cands.sort(key=lambda f: not f.get("name", "").lower().endswith(".safetensors"))
if not cands:
    print("available files: " + ", ".join(f.get("name", "?") for f in files), file=sys.stderr)
    sys.exit(1)
f = cands[0]
print(f["name"] + "\t" + f["downloadUrl"])
' "$pattern")" || { echo "[FAIL] '$name': no file matching /$pattern/ in version $version_id"; return 1; }

    local tab=$'\t'
    file="${picked%%"$tab"*}"
    url="${picked#*"$tab"}"
    file="$(basename "$file")"
    # use the configured host, and add the token
    url="https://${CIVITAI_HOST}/${url#*://*/}"
    case "$url" in *\?*) url="${url}&token=${CIVITAI_TOKEN}" ;; *) url="${url}?token=${CIVITAI_TOKEN}" ;; esac

    if [ -s "$dir/$file" ]; then
        touch "$marker"
        echo "[skip] $subdir/$file already exists"
        return 0
    fi

    echo "[civitai] downloading '$name' -> $subdir/$file"
    if curl -fsSL --retry 3 --retry-delay 5 -o "$dir/$file.part" "$url"; then
        mv "$dir/$file.part" "$dir/$file"
        touch "$marker"
        echo "[ok]   $subdir/$file"
    else
        rm -f "$dir/$file.part"
        echo "[FAIL] '$name' ($subdir/$file)"
        return 1
    fi
}

# Packages that ComfyUI itself manages. A custom node must never change them: some
# repositories ship a "pip freeze" style requirements.txt that would downgrade them and
# trigger "Version Compatibility Warning" popups in the UI.
CORE_MANAGED_REGEX='^[[:space:]]*(comfyui[-_]frontend[-_]package|comfyui[-_]workflow[-_]templates|comfyui[-_]embedded[-_]docs|comfy[-_]kitchen)[[:space:]]*($|[=<>!~;#]|\[)'

install_node_requirements() {
    local name="$1" req="$2"
    local filtered
    filtered="$(mktemp "$(dirname "$req")/.req_filtered.XXXXXX")"
    grep -v -i -E "$CORE_MANAGED_REGEX" "$req" > "$filtered" || true

    local dropped
    dropped="$(grep -i -E "$CORE_MANAGED_REGEX" "$req" | tr '\n' ' ')"
    [ -n "$dropped" ] && echo "[info] $name: ignoring ComfyUI-managed pins in its requirements: $dropped"

    pip_install_requirements "$filtered" \
        || echo "[warn] requirements install for $name failed"
    rm -f "$filtered"
}

install_node() {
    local repo="$1"
    local name; name="$(basename "$repo" .git)"
    local dir="$COMFY/custom_nodes/$name"

    if [ -d "$dir/.git" ]; then
        echo "[skip] node $name already installed"
    else
        echo "[git] cloning $name"
        git clone --depth 1 "$repo" "$dir" || { echo "[FAIL] node $name"; return 1; }
    fi

    local skip_req=0 n
    for n in "${NODES_WITHOUT_REQUIREMENTS[@]}"; do
        [ "$n" = "$name" ] && skip_req=1
    done
    if [ -f "$dir/requirements.txt" ] && [ "$skip_req" = "0" ]; then
        install_node_requirements "$name" "$dir/requirements.txt"
    fi
    echo "[ok]   node $name"
}

update_comfyui() {
    if [ "$COMFYUI_VERSION" = "skip" ]; then
        echo "[skip] ComfyUI update disabled (COMFYUI_VERSION=skip)"
        return 0
    fi

    cd "$COMFY" || return 1
    git fetch --tags --quiet origin || { echo "[warn] git fetch failed, keeping current ComfyUI"; return 1; }

    local target="$COMFYUI_VERSION"
    if [ "$target" = "latest" ]; then
        target="$(git tag --sort=-v:refname | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | head -n1)"
    fi
    if [ -z "$target" ]; then
        echo "[warn] could not determine target ComfyUI version"
        return 1
    fi

    local current
    current="$(git describe --tags --exact-match 2>/dev/null || true)"
    if [ "$current" = "$target" ]; then
        echo "[skip] ComfyUI already at $target"
        return 0
    fi

    echo "[comfyui] updating ${current:-unknown version} -> $target"
    if ! git checkout -q "$target"; then
        echo "[FAIL] git checkout $target"
        return 1
    fi

    pip_install_requirements requirements.txt || echo "[warn] ComfyUI requirements install failed"
    echo "[ok]   ComfyUI now at $(git describe --tags 2>/dev/null || echo "$target")"
}

# Start a background job, but never more than MAX_PARALLEL at once.
# A failing job writes a line to FAIL_FILE.
# NOTE: jobs are tracked by explicit PID. A bare "wait" would never return
# here, because the log redirection above (exec > >(tee ...)) keeps a child
# process alive until the script exits.
JOB_PIDS=()
alive_jobs() {
    local n=0 p
    for p in "${JOB_PIDS[@]}"; do
        kill -0 "$p" 2>/dev/null && n=$((n + 1))
    done
    echo "$n"
}
run_job() {
    while [ "$(alive_jobs)" -ge "$MAX_PARALLEL" ]; do
        sleep 1
    done
    ( "$@" || echo "failed: $*" >> "$FAIL_FILE" ) &
    JOB_PIDS+=($!)
}

# Prints size and current speed of all running downloads every PROGRESS_INTERVAL seconds
progress_monitor() {
    local prev_file="$STATE_DIR/progress.prev" cur_file="$STATE_DIR/progress.cur"
    local last now elapsed
    : > "$prev_file"
    last="$(date +%s)"
    while true; do
        sleep "$PROGRESS_INTERVAL"
        now="$(date +%s)"
        elapsed=$(( now - last )); [ "$elapsed" -lt 1 ] && elapsed=1
        last="$now"

        find "$COMFY/models" "$STATE_DIR" -type f \
            \( -name '*.part' -o -path "$STATE_DIR/dl.*/*" \) \
            -printf '%f\t%s\n' 2>/dev/null | sort > "$cur_file"

        if [ -s "$cur_file" ]; then
            echo "[progress] $(date +%H:%M:%S) active downloads:"
            # speed = growth since the last sample; a file seen for the first time
            # counts as started at the beginning of the interval
            awk -F'\t' -v el="$elapsed" '
                FILENAME == ARGV[1] { prev[$1] = $2; next }
                {
                    size = $2
                    sp = ($1 in prev) ? (size - prev[$1]) / el : size / el
                    if (sp < 0) sp = 0
                    tot += sp
                    printf "           %-68s %7.2f GB  %7.1f MB/s\n", $1, size / 1073741824, sp / 1048576
                }
                END { printf "           %-68s %10s  %7.1f MB/s\n", "total", "", tot / 1048576 }
            ' "$prev_file" "$cur_file"
        else
            echo "[progress] $(date +%H:%M:%S) no active downloads (waiting for node installs or remaining jobs)"
        fi
        cp "$cur_file" "$prev_file"
    done
}

# ---------------------------------------------------------------------------
# Run
# ---------------------------------------------------------------------------

if [ ! -d "$COMFY" ]; then
    echo "ERROR: $COMFY not found - check the ComfyUI path of this template"
    exit 1
fi

echo "Free disk space on /workspace:"
df -h /workspace | tail -n 1

# 1) ComfyUI core first (the custom nodes need a recent core)
update_comfyui || echo "[warn] ComfyUI update did not complete - H3 nodes may be missing"

# 2) Start all downloads in the background ...
progress_monitor &
MONITOR_PID=$!
for entry in "${HF_FILES[@]}"; do
    IFS='|' read -r subdir url outname <<< "$entry"
    run_job download_hf "$subdir" "$url" "$outname"
done
for entry in "${CIVITAI_LORAS[@]}"; do
    run_job download_civitai_lora "${entry%%|*}" "${entry#*|}"
done
for entry in "${CIVITAI_MODELS[@]}"; do
    IFS='|' read -r mname mversion msubdir mpattern <<< "$entry"
    run_job download_civitai_model "$mname" "$mversion" "$msubdir" "$mpattern"
done

# 3) ... and install the custom nodes meanwhile (one after another)
for repo in "${CUSTOM_NODES[@]}"; do
    install_node "$repo" || echo "failed: node $repo" >> "$FAIL_FILE"
done

echo "[progress] node installs finished, waiting for the remaining downloads ..."
for pid in "${JOB_PIDS[@]}"; do
    wait "$pid" 2>/dev/null || true
done
kill "$MONITOR_PID" 2>/dev/null || true
wait "$MONITOR_PID" 2>/dev/null || true

### --- Ollama for the Enhanced Prompt Editor + H3 Prompt Writer --------------
# Source model (text part only when pulled from Hugging Face)
OLLAMA_MODEL="hf.co/DavidAU/Qwen3.5-9B-The-Defiant-Fable-Uncensored-Heretic-NEO-IMATRIX-MAX-MTP-GGUF:Q6_K"
# Matching vision file, and the name of the combined model (select this one in the nodes).
# For a model with built-in vision (e.g. gemma4:12b), set OLLAMA_MMPROJ_URL=""
OLLAMA_MMPROJ_URL="https://huggingface.co/DavidAU/Qwen3.5-9B-The-Defiant-Fable-Uncensored-Heretic-NEO-IMATRIX-MAX-MTP-GGUF/resolve/main/mmproj-F16.gguf"
OLLAMA_VISION_MODEL="fable-vision"
OLLAMA_LOG="/workspace/ollama.log"
export OLLAMA_MODELS="/workspace/ollama/models"   # persistent volume
export OLLAMA_HOST="127.0.0.1:11434"
export OLLAMA_KEEP_ALIVE="30s"                    # free VRAM 30 s after last use
export OLLAMA_CONTEXT_LENGTH=8192

# Combine the pulled model with its mmproj file. Returns 0 if the result has vision.
ollama_add_vision() {
    local dir="/workspace/ollama/build" n
    local mmproj="$dir/mmproj.gguf"

    if ollama show "$OLLAMA_VISION_MODEL" 2>/dev/null | grep -qw vision; then
        echo "[vision] $OLLAMA_VISION_MODEL already exists"
        return 0
    fi

    mkdir -p "$dir"
    ollama show --modelfile "$OLLAMA_MODEL" > "$dir/Modelfile" || return 1
    n=$(grep -c '^FROM' "$dir/Modelfile")
    if [ "$n" -ne 1 ]; then
        echo "[vision] ERROR: expected 1 FROM line, found $n"
        return 1
    fi

    echo "[vision] downloading mmproj"
    curl -fsSL --retry 5 --retry-delay 3 -o "$mmproj" "$OLLAMA_MMPROJ_URL" || return 1
    echo "FROM $mmproj" >> "$dir/Modelfile"
    ollama create "$OLLAMA_VISION_MODEL" -f "$dir/Modelfile" || return 1
    rm -rf "$dir"    # Ollama keeps its own copy

    ollama show "$OLLAMA_VISION_MODEL" | grep -qw vision
}

provisioning_ollama() {
    mkdir -p "$OLLAMA_MODELS"

    # point the default model folder at the persistent one, so any Ollama server
    # (including one that EPE starts on its own) sees the same models
    mkdir -p "$HOME/.ollama"
    if [ ! -e "$HOME/.ollama/models" ]; then
        ln -s "$OLLAMA_MODELS" "$HOME/.ollama/models"
    fi

    # 1) install (installer needs zstd; no systemd in vast containers, so it only drops the binary)
    if ! command -v ollama >/dev/null 2>&1; then
        apt-get update -qq && apt-get install -y -qq zstd curl
        curl -fsSL https://ollama.com/install.sh | sh
    fi

    # 2) start the server detached, unless it is already running (>> so the log isn't overwritten)
    if ! curl -fs "http://${OLLAMA_HOST}/api/version" >/dev/null 2>&1; then
        setsid nohup ollama serve >> "$OLLAMA_LOG" 2>&1 &
        for _ in $(seq 1 30); do
            curl -fs "http://${OLLAMA_HOST}/api/version" >/dev/null 2>&1 && break
            sleep 1
        done
    fi

    # 3) pull the model, add vision, then load it into VRAM; backgrounded so provisioning isn't held up
    (
        ollama pull "$OLLAMA_MODEL" || exit 1
        load_model="$OLLAMA_MODEL"
        if [ -n "$OLLAMA_MMPROJ_URL" ]; then
            if ollama_add_vision; then
                echo "[vision] OK: $OLLAMA_VISION_MODEL is ready"
                load_model="$OLLAMA_VISION_MODEL"
            else
                echo "[vision] FAILED: only the text model is available"
            fi
        fi
        curl -s "http://${OLLAMA_HOST}/api/generate" \
             -d "{\"model\":\"${load_model}\",\"keep_alive\":\"10m\"}" >/dev/null
    ) >> "$OLLAMA_LOG" 2>&1 &
}
provisioning_ollama

# 4) Safety net: re-apply ComfyUI's own requirements after all nodes are installed, so no
#    custom node can leave the core packages behind what the backend expects.
echo "[comfyui] re-applying ComfyUI requirements (repair pass) ..."
( cd "$COMFY" && pip_install_requirements requirements.txt ) \
    || echo "[warn] ComfyUI requirements repair pass failed"
python3 - <<'PYV' || true
import importlib.metadata as m
for n in ("comfyui-frontend-package", "comfyui-workflow-templates", "comfyui-embedded-docs", "comfy-kitchen"):
    try:
        print(f"[versions] {n} {m.version(n)}")
    except Exception:
        print(f"[versions] {n} not installed")
PYV

failed="$(wc -l < "$FAIL_FILE")"
if [ "$failed" -gt 0 ]; then
    echo "--- failed items:"
    cat "$FAIL_FILE"
fi
rm -f "$FAIL_FILE"

echo "=== Provisioning (H3 Video) finished: $(date) - failed items: $failed ==="
exit 0
