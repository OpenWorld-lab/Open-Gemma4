# Open-Gemma4

Roda o **Gemma 4 12B** em qualquer computador, **só com a CPU**, sem placa de vídeo.

O script vê quanta RAM a máquina tem e escolhe sozinho a versão do modelo que cabe nela. Depois baixa o [llama.cpp](https://github.com/ggml-org/llama.cpp) certo para o sistema e abre o chat.

## Como usar

**Windows** (PowerShell):

```powershell
irm https://raw.githubusercontent.com/OpenWorld-lab/Open-Gemma4/main/gemma.ps1 | iex
```

Ou clone o repositório e rode:

```powershell
powershell -ExecutionPolicy Bypass -File .\gemma.ps1
```

**Linux / macOS**:

```bash
curl -fsSL https://raw.githubusercontent.com/OpenWorld-lab/Open-Gemma4/main/gemma.sh | bash
```

Ou, com o repositório clonado: `./gemma.sh`

Na primeira vez ele baixa tudo (entre 4 e 10 GB, dependendo da máquina). Se a internet cair, é só rodar de novo: o download continua de onde parou.

## Modos

| Comando | O que faz |
|---|---|
| `gemma.ps1` / `./gemma.sh` | Chat no terminal |
| `gemma.ps1 server` / `./gemma.sh server` | Interface web e API compatível com OpenAI em `http://localhost:8080` |
| `gemma.ps1 info` / `./gemma.sh info` | Mostra o que foi detectado, sem baixar nada |

## Qual versão do modelo cada máquina recebe

| RAM total | Versão | Download | Qualidade |
|---|---|---|---|
| 24 GB ou mais | Q6_K | 9,8 GB | quase igual ao original |
| 20 GB | Q5_K_M | 8,4 GB | ótima |
| 14 GB | QAT Q4 (oficial do Google) | 7,0 GB | muito boa |
| 10 GB | Q3_K_M | 5,7 GB | boa |
| menos de 10 GB | IQ2_M | 4,2 GB | ok; com menos de 8 GB fica bem lento |

Para forçar uma versão: `gemma.ps1 -Quant Q3_K_M` ou `QUANT=Q3_K_M ./gemma.sh`.
Outras opções: contexto (`-Ctx` / `CTX=`), threads (`-Threads` / `THREADS=`) e porta (`-Port` / `PORT=`).

## Velocidade esperada

Na CPU, um notebook comum gera algo entre 2 e 6 palavras por segundo. Para ficar mais rápido:

- feche o navegador e outros programas pesados;
- deixe o notebook na tomada, no modo de desempenho máximo.

## Como funciona

- **Quantização:** os pesos do modelo são guardados com menos bits (2 a 6, em vez de 16). Assim, um modelo de 24 GB cai para 4 a 10 GB e cabe na RAM.
- **llama.cpp:** executa o modelo na CPU usando as instruções vetoriais do processador (AVX2, AVX-512, NEON). O pacote detecta sozinho o que a CPU suporta.
- **`-ngl 0`:** nenhuma camada vai para a GPU, mesmo que a máquina tenha uma.
- **mmap:** o modelo é lido direto do disco sob demanda. Por isso ainda roda, devagar, quando falta RAM.

## Créditos

- Modelo: [Gemma 4](https://huggingface.co/google/gemma-4-12B-it), do Google. Uso sujeito aos termos do Gemma.
- Arquivos quantizados: [google](https://huggingface.co/google/gemma-4-12B-it-qat-q4_0-gguf) e [unsloth](https://huggingface.co/unsloth/gemma-4-12b-it-GGUF).
- Motor: [llama.cpp](https://github.com/ggml-org/llama.cpp) (MIT).
