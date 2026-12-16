#!/usr/bin/env bash
# Run with: bash tests/ai-profile.sh (requires Nix and jq; no builds or model downloads).
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
nix eval --json --no-write-lock-file \
  "path:$repo#nixosConfigurations.margot.config.services.llama-swap.settings" \
  | jq -e '
    . as $settings
    # Removed as unused; guard against accidental reintroduction.
    | ([.models | keys[] | select(test("^(deepseek-|qwen3-14b|qwen3-vl-)"))] == [])
      and ($settings.models["qwen3.8-27b:q8"].cmd | contains("--spec-type draft-mtp"))
      # Qwen4 needs mmap for on-demand engram reads; other models retain DirectIO.
      and ($settings.models["qwen4-35b-a3b:q8"] as $m
        | ($m.cmd | split("\n")) as $args
        | ($m.capabilities == {in: ["text", "image"], out: ["text"], context: 262144, tools: true})
          and ([
            "--hf-repo unsloth/Qwen4-35B-A3B-GGUF:UD-Q8_K_XL",
            "--load-mode mmap",
            "--lazy-mode on",
            "-ot per_layer_token_embd=CPU",
            "--cache-type-k q8_0",
            "--cache-type-v q8_0",
            "--spec-type draft-mtp",
            "--spec-draft-n-max 2",
            "--reasoning-preserve",
            "--temp 1.0",
            "--top-p 0.95",
            "--top-k 20",
            "--min-p 0.0"
          ] - $args == [])
          and ([$args[] | select(startswith("--load-mode "))] == ["--load-mode mmap"])
          and ($args | index("--no-mmproj") | not)
          and (all($settings.groups[]; .members | index("qwen4-35b-a3b:q8") | not)))
      and (all($settings.models | to_entries[]
        | select(.key != "qwen4-35b-a3b:q8" and (.value.cmd | contains("/bin/llama-server")));
        [.value.cmd | split("\n")[] | select(startswith("--load-mode "))] == ["--load-mode dio"]))
      and ($settings.models["qwen3.5-4b:camera-q8"].ttl == 0)
      and ($settings.models["qwen3.5-4b:camera-q8"].cmd | contains("--hf-repo unsloth/Qwen3.5-4B-GGUF:Q8_0"))
      and ($settings.models["qwen3.5-4b:camera-q8"].cmd | contains("--reasoning off"))
      and ($settings.models["qwen3.5-4b:camera-q8"].capabilities.in == ["text", "image"])
      and ($settings.groups.camera.persistent == true)
      and ($settings.groups.camera.members == ["qwen3.5-4b:camera-q8", "embeddinggemma-2:q8"])
      # Frigate semantic search embeddings: resident, multimodal, with the media
      # marker pinned to the default Frigate falls back to.
      and ($settings.models["embeddinggemma-2:q8"] as $e
        | ($e.cmd | contains("--hf-repo ggml-org/embeddinggemma-2-GGUF:Q8_0"))
          and ($e.cmd | contains("--embeddings"))
          and ($e.cmd | contains("--reasoning-preserve") | not)
          and ($e.ttl == 0)
          and ($e.env == ["LLAMA_MEDIA_MARKER=<__media__>"])
          and ($e.capabilities == {in: ["text", "image"], context: 8192}))
      and ($settings.groups.camera.exclusive == false)
      and ($settings.hooks.on_startup.preload == ["qwen3.5-4b:camera-q8", "embeddinggemma-2:q8"])
      and ($settings.selectors["camera-vlm-deep"].targets == ["qwen3.8-27b:q8"])
      # Flash-Next runs on the Strata engine as regular swappable models, not as a
      # proxied peer; both variants share one config shape and differ in pack and files.
      and ($settings.peers == null)
      and all(
        ["qwen3.8-flash-next:ud-iq4-xs", "unsloth-ud-iq4_xs"],
        ["qwen3.8-flash-next:huihui-ud-iq4-xs", "huihui-abliterated-v2-ud-iq4_xs"];
        .[0] as $id | .[1] as $pack
        | $settings.models[$id]
        | (.cmd | split("\n")) as $args
        | ($args[0] | endswith("/bin/strata-server"))
          and (["--engine strata", "--port ${PORT}", "--no-api-key"] - $args == [])
          and (.cmd | contains("-strata-\($pack).json"))
          and (.proxy == "http://127.0.0.1:${PORT}")
          and (.capabilities == {in: ["text", "image"], out: ["text"], context: 262144, tools: true})
          and (all($settings.groups[]; .members | index($id) | not)))
      and ($settings.models["qwen4-35b-a3b:strata-ultra"] as $m
        | ($m.cmd | split("\n")) as $args
        | ($args[0] | test("/[^/]+-strata-qwen4-[^/]+/bin/strata-server$"))
          and (["--engine strata", "--host 127.0.0.1", "--port ${PORT}", "--no-api-key"] - $args == [])
          and ($m.cmd | contains("-strata-qwen4-ultra.json"))
          and ($m.proxy == "http://127.0.0.1:${PORT}")
          and ($m.capabilities == {in: ["text", "image"], out: ["text"], context: 262144, tools: true})
          and (all($settings.groups[]; .members | index("qwen4-35b-a3b:strata-ultra") | not))
          and ($settings.hooks.on_startup.preload | index("qwen4-35b-a3b:strata-ultra") | not))
      # Chat-only models: text capabilities without the tools key (no agentic use).
      and ($settings.models["gemma-4-12b:q8"].capabilities == {in: ["text"], out: ["text"], context: 131072})
      and ($settings.models["gemma-4-12b:q8"].cmd | contains("--hf-repo unsloth/gemma-4-12b-it-GGUF:Q8_0"))
      and ($settings.models["gemma-4-12b:q8"].cmd | contains("--reasoning-preserve") | not)
      # Nemotron 3.5 Bolt replaces Nemotron 3; Bolt E4B is text-only.
      and ([$settings.models | keys[] | select(startswith("nemotron-3-"))] == [])
      and ($settings.models["nemotron-3.5-bolt-e4b:q8"] as $m
        | ($m.capabilities == {in: ["text"], out: ["text"], context: 65536, tools: true})
          and ($m.cmd | contains("--hf-repo unsloth/NVIDIA-Nemotron-3.5-Bolt-E4B-GGUF:UD-Q8_K_XL"))
          and ($m.cmd | contains("--no-mmproj"))
          and ($m.cmd | contains("--spec-type draft-dflash")))
      and all(
        ["nemotron-3.5-bolt-74b-a9b:q4", "unsloth/NVIDIA-Nemotron-3.5-Bolt-74B-A9B-GGUF:UD-Q4_K_XL"],
        ["muse-glimmer-30b:q8", "unsloth/Muse-Glimmer-30B-GGUF:Q8_0"];
        .[1] as $repo
        | $settings.models[.[0]]
        | (.capabilities.in == ["text", "image"])
          and (.capabilities.tools == true)
          and (.cmd | contains("--hf-repo \($repo)"))
          and (.cmd | contains("--spec-type draft-dflash"))
          and (.cmd | contains("--no-mmproj") | not))
      # Diffusion uses its own backend, shares the interactive swap group,
      # and must not disturb the persistent camera worker.
      and (
        $settings.models["qwen-image-2.1:q4"] as $image
        | ($image.cmd | split("\n")) as $imageArgs
        | ($imageArgs[0] | endswith("/bin/sd-server"))
          and ([
            "--listen-ip 127.0.0.1",
            "--listen-port ${PORT}",
            "--max-vram 24",
            "--vae-tiling",
            "--threads 8",
            "--width 1024",
            "--height 1024",
            "--batch-count 1",
            "--steps 20",
            "--cfg-scale 6.0",
            "--sampling-method euler",
            "--seed -1"
          ] - $imageArgs == [])
          and ($image.cmd | test("--diffusion-model /nix/store/[^\\n]+-qwen-image-2\\.1-Q4_K_M\\.gguf"))
          and ($image.cmd | test("--llm /nix/store/[^\\n]+-Qwen3-VL-8B-Instruct-UD-Q4_K_XL\\.gguf"))
          and ($image.cmd | test("--llm_vision /nix/store/[^\\n]+-mmproj-F16\\.gguf"))
          and ($image.cmd | test("--vae /nix/store/[^\\n]+-qwen_image_2\\.1_vae_bf16\\.safetensors"))
          and (all($imageArgs[]; startswith("--flow-shift") or startswith("--hf-repo") | not))
          and ($image.proxy == "http://127.0.0.1:${PORT}")
          and ($image.checkEndpoint == "/v1/models")
          and ($image.ttl == 300)
          and ($image.concurrencyLimit == 1)
          and ($image.sendLoadingState == false)
          and ($image.filters.setParams.n == 1)
          and ($image.capabilities == {in: ["text", "image"], out: ["image"]})
          and (all($settings.groups[]; .members | index("qwen-image-2.1:q4") | not))
      )
  ' > /dev/null

echo 'AI profile checks passed'
