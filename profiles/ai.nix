{
  config,
  pkgs,
  lib,
  tailnet,
  ...
}:
let
  port = 9292;
  metricsPort = 9293;

  # Strata serves Qwen3.8-Flash-Next with its experts split between the GPU cache and RAM.
  # Model files, packs and the DFlash2 drafter live in llama-swap's cache directory and are
  # prepared by hand: download the GGUF shards under models/, then build the pack with the
  # package's tools/iq_pack.py --compat-bf16.
  strataData = "/var/cache/llama-swap/strata";
  # Strata rejects unknown Host names (DNS rebinding protection); IPs and localhost pass.
  strataAllowedHosts = [
    "ai.${tailnet}.ts.net"
    config.networking.hostName
  ];
  # Engine flags as planned by upstream's launcher for this machine. With the drafter pack
  # present under ${strataData}/dflash2 the server switches drafting to DFlash2 by itself.
  mkStrataModel =
    {
      pack,
      model,
      name,
      description,
    }:
    let
      packDir = "${strataData}/packs/${pack}";
      modelPath = "${strataData}/models/${model}";
      runConfig = pkgs.writeText "strata-${pack}.json" (
        builtins.toJSON {
          exe = lib.getExe' pkgs.strata "strata";
          cwd = "${pkgs.strata}/share/strata";
          args = [
            "--pack"
            packDir
            "--native"
            modelPath
            "--expert-profile"
            "${pkgs.strata}/share/strata/data/expert-profile.bin"
            "--expert-cache"
            "17772"
            "--prefill"
            "auto"
            "--spec"
            "4"
            "--spec-min-p"
            "0.5"
            "--mtp"
            "${strataData}/mtp/rt"
            "--max-context"
            "262144"
            "--kv"
            "int8"
            "--ple-io"
            "ram"
            "--kv-resident"
            "32768"
            "--resident-budget-gib"
            "55"
            "--vision"
            "--vram-reserve-mib"
            "700"
          ];
          tokenizer = "${packDir}/tokenizer";
          # Strata picks its drafter from this name: only sets it has measured get DFlash2,
          # anything else falls back to the MTP layer, which is not prepared here. Every
          # model below is an Unsloth UD-IQ4_XS quant.
          model_name = "qwen3.8-flash-next-unsloth-ud-iq4_xs";
          backend = "hip";
          allowed_hosts = strataAllowedHosts;
          vision = {
            exe = lib.getExe' pkgs.strata "strata-vision";
            mmproj = "${strataData}/models/mmproj-Qwen3.8-Flash-Next-BF16.gguf";
            model = modelPath;
            max_tokens = 1024;
          };
        }
      );
    in
    {
      inherit name description;
      cmd = lib.concatStringsSep "\n" [
        (lib.getExe pkgs.strata)
        "--engine strata"
        "--config ${runConfig}"
        "--port \${PORT}"
        # Access control is llama-swap's, as for the llama.cpp models.
        "--no-api-key"
      ];
      # strata-server listens on IPv4 loopback only.
      proxy = "http://127.0.0.1:\${PORT}";
      capabilities = {
        "in" = [
          "text"
          "image"
        ];
        out = [ "text" ];
        context = 262144;
        tools = true;
      };
    };

  llama-swap-exporter = pkgs.buildGoModule {
    pname = "llama-swap-exporter";
    version = "unstable-2026-05-10";
    src = pkgs.fetchFromGitHub {
      owner = "squat";
      repo = "llama-swap-exporter";
      rev = "85f46187bb9cc5ed86dfe3379aaeee1de64a2470";
      hash = "sha256-3oEu7+cyFxBrSpp5289jso3LH1FmvJnvRDoum3dd5Vc=";
    };
    vendorHash = null;
    ldflags = [
      "-s"
      "-w"
      "-X github.com/squat/llama-swap-exporter/version.Version=unstable-2026-05-10"
    ];
    meta.mainProgram = "llama-swap-exporter";
  };
in
{
  services.llama-swap = {
    enable = true;
    package = pkgs.llama-swap-patched;
    inherit port;
    listenAddress = "0.0.0.0";
    openFirewall = true;
    settings =
      let
        qwenMmproj = pkgs.fetchurl {
          url = "https://huggingface.co/ggml-org/Qwen3.8-27B-GGUF/resolve/c1869413dece09109e55b7dcc2c77ef382b0d0bd/mmproj-Qwen3.8-27B-Q8_0.gguf";
          hash = "sha256-LpaKavl8412JcYkLJXubftq/IK2RRQUB+lMWKhnuM+s=";
        };
        qwenChatTemplate = pkgs.fetchurl {
          url = "https://huggingface.co/froggeric/Qwen-Fixed-Chat-Templates/resolve/855bffc49448e299789730ff92c9b8d834d6cc14/chat_template.jinja";
          hash = "sha256-5XaEuuQVYhGlVHPFpjvpdqQFo3q1vlrg5avx31NJxLI=";
        };
        # Pin both revisions and upstream LFS SHA-256s; these enter the system
        # closure on deployment, but are only loaded into RAM on demand.
        qwenImageDenoiser = pkgs.fetchurl {
          url = "https://huggingface.co/unsloth/Qwen-Image-2.1-GGUF/resolve/2c31ccd392b367a6637841a143813320a02dff55/qwen-image-2.1-Q4_K_M.gguf";
          hash = "sha256-Yx1TLnynHo2QqHxx02mXYagSA50i4zcOh0mNh3VGYP4=";
        };
        qwenImageEncoder = pkgs.fetchurl {
          url = "https://huggingface.co/unsloth/Qwen3-VL-8B-Instruct-GGUF/resolve/b93a7ee713758252c555be4210c00540df954dc2/Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf";
          hash = "sha256-49Gm6Hxcsx4FTyw7wN2C/94FL2E95e7zZlt70zybcD4=";
        };
        qwenImageVision = pkgs.fetchurl {
          url = "https://huggingface.co/unsloth/Qwen3-VL-8B-Instruct-GGUF/resolve/b93a7ee713758252c555be4210c00540df954dc2/mmproj-F16.gguf";
          hash = "sha256-1AbQPrq+/e+Goshr8MG2X54Eb3qBwhjyXeSTG0agf8Q=";
        };
        qwenImageVae = pkgs.fetchurl {
          url = "https://huggingface.co/unsloth/Qwen-Image-2.1-FP8/resolve/bb21a8ba7f0371c19ad1f72c82a5e8fc10f39939/vae/qwen_image_2.1_vae_bf16.safetensors";
          hash = "sha256-cYef/VMh5tEMPIdRPitHSxJS76fz3sKWkhSpvwam3Vw=";
        };
        llama-server = lib.getExe' pkgs.llama-cpp-rocm "llama-server";

        # Diffusion swaps with interactive LLMs; the camera group stays resident.
        mkQwenImage =
          {
            denoiser,
            name,
            description,
            sampling,
          }:
          {
            inherit name description;
            cmd = lib.concatStringsSep "\n" (
              [
                (lib.getExe pkgs.stable-diffusion-cpp-rocm)
                "--listen-ip 127.0.0.1"
                "--listen-port \${PORT}"
                "--diffusion-model ${denoiser}"
                "--llm ${qwenImageEncoder}"
                "--llm_vision ${qwenImageVision}"
                "--vae ${qwenImageVae}"
                # Limits managed GPU allocations, not total memory.
                "--max-vram 24"
                "--vae-tiling"
                "--threads 8"
                "--width 1024"
                "--height 1024"
                "--batch-count 1"
                "--seed -1"
              ]
              ++ sampling
            );
            proxy = "http://127.0.0.1:\${PORT}";
            # sd-server listens after loading the model.
            checkEndpoint = "/v1/models";
            ttl = 300;
            concurrencyLimit = 1;
            sendLoadingState = false;
            # Applies to JSON generation, not multipart editing.
            filters.setParams.n = 1;
            capabilities = {
              "in" = [
                "text"
                "image"
              ];
              out = [ "image" ];
            };
          };

        # KV dtype convention: q8 weights keep q8_0/q8_0 (max-context memory saving);
        # q4/q6 weights use f16/f16 (f16 avoids the severe long-context slowdown that
        # quantized V cache causes on gfx1151).
        mkModel =
          {
            hf ? null,
            modelUrl ? null,
            modelPath ? null,
            kv,
            ctx ? 262144,
            batchSize ? 4096,
            ubatchSize ? 2048,
            sampling ? [ ],
            extraArgs ? [ ],
            mtp ? false,
            flashAttention ? true,
            loadMode ? "dio",
            thinking ? true,
            chatTemplateFile ? null,
            reasoningFormat ? null,
            lora ? null,
            mmproj ? null,
            imageMinTokens ? null,
            imageMaxTokens ? null,
            ttl ? -1,
            vision ? false,
            tools ? false,
            name ? null,
            description ? null,
          }:
          {
            cmd = lib.concatStringsSep "\n" (
              [
                llama-server
                "--host ::1"
              ]
              ++ lib.optionals (hf != null) [
                "--hf-repo ${hf}"
              ]
              ++ lib.optionals (modelUrl != null) [
                "--model ${modelPath}"
                "--model-url ${modelUrl}"
              ]
              ++ [
                "--port \${PORT}"
              ]
              ++ lib.optionals (lora != null) [
                "--lora ${lora}"
              ]
              ++ lib.optionals (mmproj != null) [
                "--mmproj ${mmproj}"
              ]
              ++ lib.optionals (imageMinTokens != null) [
                "--image-min-tokens ${toString imageMinTokens}"
              ]
              ++ lib.optionals (imageMaxTokens != null) [
                "--image-max-tokens ${toString imageMaxTokens}"
              ]
              ++ [
                "--ctx-size ${toString ctx}"
                "--batch-size ${toString batchSize}"
                "--ubatch-size ${toString ubatchSize}"
                "--cache-reuse 256"
                "--threads 16"
                "--threads-batch 32"
                "--kv-unified"
                "-ngl 999"
                "-fa ${if flashAttention then "on" else "off"}"
                "--cache-type-k ${kv}"
                "--cache-type-v ${kv}"
                "--load-mode ${loadMode}"
              ]
              ++ sampling
              ++ [
                "--repeat-penalty 1.0"
                "--jinja"
                "--metrics"
                "--slots"
              ]
              ++ lib.optionals (chatTemplateFile != null) [
                "--chat-template-file ${chatTemplateFile}"
              ]
              ++ lib.optionals (reasoningFormat != null) [
                "--reasoning-format ${reasoningFormat}"
              ]
              ++ lib.optionals mtp (
                lib.optional (modelPath != null) "--spec-draft-model ${modelPath}"
                ++ [
                  "--spec-type draft-mtp"
                  "--spec-draft-n-max 2"
                ]
              )
              ++ lib.optionals thinking [
                "--reasoning-preserve"
                "--chat-template-kwargs '{\"preserve_thinking\":true}'"
              ]
              ++ extraArgs
            );
            capabilities = {
              "in" = [ "text" ] ++ lib.optional vision "image";
              out = [ "text" ];
              context = ctx;
            }
            // lib.optionalAttrs tools {
              inherit tools;
            };
          }
          // lib.optionalAttrs (ttl != null) { inherit ttl; }
          // lib.optionalAttrs (name != null) { inherit name; }
          // lib.optionalAttrs (description != null) { inherit description; };

      in
      {
        models = {
          "qwen-image-2.1:q4" = mkQwenImage {
            denoiser = qwenImageDenoiser;
            name = "Qwen Image 2.1 Q4";
            description = "On-demand image generation and editing; unloads after five idle minutes.";
            sampling = [
              "--steps 20"
              "--cfg-scale 6.0"
              "--sampling-method euler"
            ];
          };
          "nemotron-3.5-bolt-e4b:q8" = mkModel {
            # Unsloth ships no plain Q8_0 for E4B.
            hf = "unsloth/NVIDIA-Nemotron-3.5-Bolt-E4B-GGUF:UD-Q8_K_XL";
            name = "Nemotron 3.5 Bolt E4B Q8";
            description = "Nemotron 3.5 Bolt E4B for fast tool calling and agentic workloads.";
            tools = true;
            kv = "q8_0";
            ctx = 65536;
            sampling = [
              "--temp 1.0"
              "--top-p 0.95"
            ];
            extraArgs = [
              # Text-only per the model card; the repo's inherited Gemma 4
              # projector would otherwise auto-load.
              "--no-mmproj"
              # llama.cpp auto-fetches the dflash drafter from the HF repo.
              "--spec-type draft-dflash"
              "--spec-draft-n-max 7"
            ];
          };
          "nemotron-3.5-bolt-74b-a9b:q4" = mkModel {
            hf = "unsloth/NVIDIA-Nemotron-3.5-Bolt-74B-A9B-GGUF:UD-Q4_K_XL";
            name = "Nemotron 3.5 Bolt 74B A9B Q4";
            description = "Nemotron 3.5 Bolt 74B A9B hybrid-reasoning MoE with image input.";
            # llama.cpp auto-loads the matching projector and dflash drafter from this HF repo.
            vision = true;
            tools = true;
            kv = "f16";
            ctx = 131072;
            sampling = [
              "--temp 1.0"
              "--top-p 0.95"
            ];
            extraArgs = [ "--spec-type draft-dflash" ];
          };
          "muse-glimmer-30b:q8" = mkModel {
            hf = "unsloth/Muse-Glimmer-30B-GGUF:Q8_0";
            name = "Muse Glimmer 30B Q8";
            description = "Muse Glimmer 30B dense agentic model with image input.";
            # llama.cpp auto-loads the matching projector and dflash drafter from this HF repo.
            vision = true;
            tools = true;
            kv = "q8_0";
            ctx = 131072;
            sampling = [
              "--temp 1.0"
              "--top-p 0.95"
              "--top-k 64"
            ];
            extraArgs = [ "--spec-type draft-dflash" ];
          };
          "qwen4-35b-a3b:q8" = mkModel {
            # https://unsloth.ai/docs/models/qwen4
            # llama.cpp auto-loads the matching vision projector from this repo.
            hf = "unsloth/Qwen4-35B-A3B-GGUF:UD-Q8_K_XL";
            name = "Qwen4 35B A3B UD-Q8_K_XL";
            description = "Qwen4 35B MoE with image input, tool calling and MTP.";
            vision = true;
            tools = true;
            kv = "q8_0";
            mtp = true;
            # Read the engram from disk on demand instead of keeping it resident.
            loadMode = "mmap";
            extraArgs = [
              "--lazy-mode on"
              "-ot per_layer_token_embd=CPU"
            ];
            sampling = [
              "--temp 1.0"
              "--top-p 0.95"
              "--top-k 20"
              "--min-p 0.0"
            ];
          };
          "qwen4-35b-a3b:strata-ultra" =
            let
              id = "qwen4-35b-a3b:strata-ultra";
              data = "${strataData}/qwen4-ultra"; # Staging: profiles/strata-qwen4.md
              context = 262144;
              source = "https://huggingface.co/strata-engine/Qwen4-35B-A3B-Strata/resolve/be0314cb8e869650794a139c336a62af475ec561";
              mtp = pkgs.fetchurl {
                url = "${source}/Qwen4-35B-A3B-MTP-ptq-e45bb9529f2e.strata";
                hash = "sha256-MyUcSw03x/HargcMhdJ2NjEKCXpzU/VZX26RFKRjIkg=";
              };
              vision = pkgs.fetchurl {
                url = "${source}/Qwen4-35B-A3B-Vision.strata";
                hash = "sha256-lQzxkk9wzHAi13qGCOJTBEHId8RmgJVXE5Le058gBbA=";
              };
              runConfig = pkgs.writeText "strata-qwen4-ultra.json" (
                builtins.toJSON {
                  exe = lib.getExe' pkgs.strata-qwen4 "strata-q4-lite";
                  args = [
                    "--model"
                    "${data}/Qwen4-35B-A3B-Ultra.strata"
                    "--ple-gguf"
                    "${data}/Qwen4-35B-A3B-PLE-Q8_0.gguf"
                    "--max-ctx"
                    (toString context)
                    "--vision"
                    "${vision}"
                    # No GPU memory reserved for the image encoder alongside Frigate.
                    "--vision-device"
                    "cpu"
                  ];
                  tokenizer = "${pkgs.strata-qwen4}/share/strata/tokenizer";
                  model_name = id;
                  backend = "hip";
                  arch = "qwen4exp_q4_lite";
                  qwen4_mtp = "${mtp}";
                  qwen4_mtp_mode = "on";
                  allowed_hosts = strataAllowedHosts;
                }
              );
            in
            {
              name = "Qwen4 35B A3B Ultra (Strata)";
              description = "Qwen4 Ultra on Strata HIP with Q8 Engram, MTP, image input, and tool calling.";
              cmd = lib.concatStringsSep "\n" [
                (lib.getExe pkgs.strata-qwen4)
                "--engine strata"
                "--config ${runConfig}"
                "--host 127.0.0.1"
                "--port \${PORT}"
                "--no-api-key"
              ];
              proxy = "http://127.0.0.1:\${PORT}";
              capabilities = {
                "in" = [
                  "text"
                  "image"
                ];
                out = [ "text" ];
                inherit context;
                tools = true;
              };
            };
          "qwen3.8-27b:q8" = mkModel {
            hf = "unsloth/Qwen3.8-27B-GGUF:Q8_0";
            name = "Qwen3.8 27B Q8";
            imageMinTokens = 1024;
            description = "Stock Qwen3.8 27B with image input support.";

            mmproj = qwenMmproj;
            chatTemplateFile = qwenChatTemplate;
            reasoningFormat = "deepseek";
            vision = true;
            tools = true;
            kv = "q8_0";
            sampling = [
              "--temp 1.0"
              "--top-p 0.95"
              "--top-k 20"
              "--min-p 0.0"
            ];
            mtp = true;
          };
          "qwen3.8-27b:rvn-ara-q8" = mkModel {
            modelUrl = "https://huggingface.co/0bserverx/Qwen3.8-27B-Heretic-Abliterated-Uncensored-GGUF/resolve/main/RVN-Q8_0-multilingual-mtp.gguf";
            modelPath = "/var/cache/llama-swap/RVN-Q8_0-multilingual-mtp.gguf";
            name = "Qwen3.8 27B RVN ARA Q8";
            imageMinTokens = 1024;
            description = "RVN ARA Qwen3.8 27B with image input support.";
            mmproj = qwenMmproj;
            chatTemplateFile = qwenChatTemplate;
            reasoningFormat = "deepseek";
            vision = true;
            tools = true;
            kv = "q8_0";
            mtp = true;
            sampling = [
              "--temp 1.0"
              "--top-p 0.95"
              "--top-k 20"
              "--min-p 0.0"
            ];
          };
          "qwen3.8-27b:rvn-ara-q6" = mkModel {
            modelUrl = "https://huggingface.co/0bserverx/Qwen3.8-27B-Heretic-Abliterated-Uncensored-GGUF/resolve/main/RVN-Q6_K-multilingual-mtp.gguf";
            modelPath = "/var/cache/llama-swap/RVN-Q6_K-multilingual-mtp.gguf";
            name = "Qwen3.8 27B RVN ARA Q6";
            imageMinTokens = 1024;
            description = "RVN ARA Qwen3.8 27B with image input support.";
            mmproj = qwenMmproj;
            chatTemplateFile = qwenChatTemplate;
            reasoningFormat = "deepseek";
            vision = true;
            tools = true;
            kv = "f16";
            mtp = true;
            sampling = [
              "--temp 1.0"
              "--top-p 0.95"
              "--top-k 20"
              "--min-p 0.0"
            ];
          };
          "qwen3.5-4b:camera-q8" = mkModel {
            # llama.cpp auto-loads the matching projector from this HF repo.
            hf = "unsloth/Qwen3.5-4B-GGUF:Q8_0";

            name = "Qwen3.5 4B Camera Q8";
            description = "Always-resident fast VLM for security camera event analysis.";

            vision = true;
            # Frigate's chat sends tool definitions to this model.
            tools = true;
            thinking = false;

            kv = "q8_0";
            ctx = 32768;

            batchSize = 2048;
            ubatchSize = 1024;

            # Never TTL-unload the camera worker.
            ttl = 0;

            # Bound per-frame cost when passing several camera frames.
            imageMinTokens = 512;
            imageMaxTokens = 1024;

            sampling = [
              "--temp 0.2"
              "--top-p 0.8"
              "--top-k 20"
              "--min-p 0.0"
            ];
            # Qwen3.5 thinks by default; keep the camera worker low-latency.
            extraArgs = [ "--reasoning off" ];
          };
          # Multimodal embeddings for Frigate semantic search (768-d, text + image).
          "embeddinggemma-2:q8" =
            mkModel {
              # llama.cpp auto-loads the matching projector from this HF repo.
              hf = "ggml-org/embeddinggemma-2-GGUF:Q8_0";
              name = "EmbeddingGemma 2 Q8";
              description = "Always-resident multimodal embeddings for Frigate semantic search.";
              thinking = false;
              kv = "q8_0";
              ctx = 8192;
              # Pooled embeddings need each input in a single ubatch.
              batchSize = 4096;
              ubatchSize = 4096;
              ttl = 0;
              extraArgs = [ "--embeddings" ];
            }
            // {
              # No embedding output modality exists in llama-swap; leave `out` unset.
              capabilities = {
                "in" = [
                  "text"
                  "image"
                ];
                context = 8192;
              };
              # Frigate cannot read the per-startup random marker through
              # llama-swap's /v/ route, so pin the default it falls back to.
              env = [ "LLAMA_MEDIA_MARKER=<__media__>" ];
            };
          "qwen3.8-flash-next:ud-iq4-xs" = mkStrataModel {
            pack = "unsloth-ud-iq4_xs";
            model = "unsloth-UD-IQ4_XS/Qwen3.8-Flash-Next-UD-IQ4_XS-00001-of-00003.gguf";
            name = "Qwen3.8 Flash Next UD-IQ4_XS";
            description = "Qwen3.8 Flash Next 125B MoE on the Strata engine, with image input.";
          };
          "qwen3.8-flash-next:huihui-ud-iq4-xs" = mkStrataModel {
            pack = "huihui-abliterated-v2-ud-iq4_xs";
            model = "huihui-abliterated-v2-UD-IQ4_XS/Qwen3.8-Flash-Next-UD-IQ4_XS-00001-of-00003.gguf";
            name = "Qwen3.8 Flash Next Huihui Abliterated UD-IQ4_XS";
            description = "Huihui abliterated v2 Qwen3.8 Flash Next on the Strata engine, with image input.";
          };
          "gemma-4-12b:q8" = mkModel {
            hf = "unsloth/gemma-4-12b-it-GGUF:Q8_0";
            name = "Gemma 4 12B Q8";
            description = "Gemma 4 12B for general chat.";
            tools = false;
            # Thinking is opt-in via a <|think|> token in the system prompt, so there is
            # no reasoning to preserve between turns.
            thinking = false;
            kv = "q8_0";
            ctx = 131072;
            # Gemma 4 card: temperature=1.0, top_p=0.95, top_k=64 for all use cases.
            sampling = [
              "--temp 1.0"
              "--top-p 0.95"
              "--top-k 64"
            ];
          };
        };

        healthCheckTimeout = 7200;
        globalTTL = 1800;
        logTimeFormat = "rfc3339";
        logToStdout = "both";
        sendLoadingState = true;
        unloadTimeout = 60;
        groups = {
          camera = {
            swap = false;
            exclusive = false;
            persistent = true;
            members = [
              "qwen3.5-4b:camera-q8"
              "embeddinggemma-2:q8"
            ];
          };
        };

        hooks = {
          on_startup = {
            preload = [
              "qwen3.5-4b:camera-q8"
              "embeddinggemma-2:q8"
            ];
          };
        };

        selectors = {
          "camera-vlm" = {
            strategy = "pin";
            targets = [
              "qwen3.5-4b:camera-q8"
            ];
            name = "Camera VLM";
            description = "Fast always-resident security camera vision model.";
          };

          "camera-vlm-deep" = {
            strategy = "pin";
            targets = [
              "qwen3.8-27b:q8"
            ];
            name = "Camera VLM Deep";
            description = "High-quality security camera visual analysis model.";
          };
        };

        performance = {
          disabled = false;
          every = "15s";
        };
      };
  };

  # Prometheus scrapes the exporter from the LAN, like llama-swap on port 9292.
  networking.firewall.allowedTCPPorts = [ metricsPort ];

  systemd.services.llama-swap-exporter = {
    description = "Prometheus exporter for llama-swap and llama.cpp";
    after = [ "llama-swap.service" ];
    wants = [ "llama-swap.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      ExecStart = "${lib.getExe llama-swap-exporter} --upstream http://127.0.0.1:${toString port} --web.listen-address 0.0.0.0:${toString metricsPort}";
      Restart = "on-failure";
      DynamicUser = true;
      NoNewPrivileges = true;
      PrivateDevices = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      RestrictAddressFamilies = [
        "AF_INET"
        "AF_INET6"
        "AF_UNIX"
      ];
    };
  };

  # shortcut-debt: imperative `tailscale serve` instead of services.tailscale.serve
  # (needs the https front-end this format cannot express) — see profiles/tailscale.nix.
  systemd.services.tailscale-serve-ai = import ./tailscale-serve-service.nix {
    inherit config lib pkgs;
    name = "ai";
    target = "http://127.0.0.1:${toString port}";
    upstreamUnits = [ "llama-swap.service" ];
  };

  systemd.services.llama-swap.serviceConfig = {
    LimitMEMLOCK = "infinity";
    # The upstream module sets ProcSubset = "pid", which hides /proc/meminfo, /proc/stat
    # and /proc/loadavg - the performance monitor's gopsutil reads need them. Relax it so
    # system CPU/RAM/load metrics work (other processes stay hidden via ProtectProc).
    ProcSubset = lib.mkForce "all";
    Environment = [
      # rocm-smi (GPU backend for the performance monitor) is appended to PATH.
      "PATH=/run/current-system/sw/bin:${pkgs.rocmPackages.rocm-smi}/bin"
      "LD_LIBRARY_PATH=/run/opengl-driver/lib:/run/opengl-driver-32/lib"
      # Strix Halo (gfx1151) ROCm tuning:
      # Force correct gfx1151 identification on recent kernels (else misdetected as gfx1100).
      "HSA_OVERRIDE_GFX_VERSION=11.5.1"
      # Avoid the buggy SDMA copy path on unified memory.
      "HSA_ENABLE_SDMA=0"
      # Use hipBLASLt GEMMs when loadable (rocBLAS falls back silently otherwise).
      "ROCBLAS_USE_HIPBLASLT=1"
    ];
  };
}
