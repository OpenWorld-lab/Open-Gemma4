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
| 8 a 10 GB | IQ2_M | 4,2 GB | ok |
| menos de 8 GB | Gemma 4 E2B (modelo menor, oficial do Google) | 3,4 GB | boa para o tamanho |

Também dá para escolher o **Gemma 4 E4B** (5,2 GB), o irmão médio: `gemma.ps1 -Quant E4B` ou `QUANT=E4B ./gemma.sh`.

Para forçar uma versão: `gemma.ps1 -Quant Q3_K_M` ou `QUANT=Q3_K_M ./gemma.sh` (opções: Q6_K, Q5_K_M, QAT_Q4, Q3_K_M, IQ2_M, E4B, E2B).
Outras opções: contexto (`-Ctx` / `CTX=`), threads (`-Threads` / `THREADS=`) e porta (`-Port` / `PORT=`).

## Tempo de resposta por quantidade de RAM

Medido num notebook com i5-13420H e 16 GB de RAM, só na CPU: **1,9 tokens/s** gerando e **4,5 tokens/s** lendo o prompt.
As linhas do 12B marcadas como estimativa partem dessa medição, porque, na CPU, a velocidade cai na mesma proporção em que o modelo cresce: ele é lido inteiro da memória a cada token. O E4B e o E2B foram medidos no mesmo notebook. Eles são mais rápidos do que o tamanho do arquivo sugere, porque boa parte do arquivo é uma tabela da qual só uma linha é lida por token.

| RAM do PC | Versão | Tamanho | Tokens/s (geração) | Resposta de ~150 palavras (200 tokens) |
|---|---|---|---|---|
| 24 GB ou mais | Q6_K | 9,8 GB | ~1,4 (estimado) | ~2 min 25 s |
| 20 GB | Q5_K_M | 8,4 GB | ~1,6 (estimado) | ~2 min 05 s |
| 14 a 16 GB | QAT Q4 | 7,0 GB | **1,9 (medido)** | **~1 min 45 s** |
| 10 a 12 GB | Q3_K_M | 5,7 GB | ~2,3 (estimado) | ~1 min 27 s |
| 8 GB | IQ2_M | 4,2 GB | ~3,2 (estimado) | ~1 min 03 s |
| 8 GB (modelo médio) | Gemma 4 E4B | 5,2 GB | **6,3 (medido)** | **~32 s** |
| menos de 8 GB | Gemma 4 E2B | 3,4 GB | **12,7 (medido)** | **~16 s** |

Para ler a tabela:

- Mais RAM dá **mais qualidade**, não mais velocidade: o script escolhe uma versão maior, e quanto maior a versão, mais devagar ela gera.
- O que mais muda a velocidade é a **memória** do PC. Um desktop com DDR5 em dual channel pode ser 2 a 3 vezes mais rápido que um notebook.
- O Gemma 4 "pensa" antes de responder (`[Start thinking]`). Esse pensamento também gera tokens, então a resposta completa pode levar 2 a 4 vezes o tempo da tabela.
- Para ficar mais rápido: feche o navegador e outros programas pesados, deixe o notebook na tomada e no modo de desempenho máximo.

Mediu no seu PC? Abra uma issue com a CPU, a RAM e os números de `[ Prompt | Generation ]` que aparecem no chat, para a tabela ficar mais precisa.

## Como funciona

- **Quantização:** os pesos do modelo são guardados com menos bits (2 a 6, em vez de 16). Assim, um modelo de 24 GB cai para 4 a 10 GB e cabe na RAM.
- **llama.cpp:** executa o modelo na CPU usando as instruções vetoriais do processador (AVX2, AVX-512, NEON). O pacote detecta sozinho o que a CPU suporta.
- **`-ngl 0`:** nenhuma camada vai para a GPU, mesmo que a máquina tenha uma.
- **mmap:** o modelo é lido direto do disco sob demanda. Por isso ainda roda, devagar, quando falta RAM.

## Créditos

- Modelo: [Gemma 4](https://huggingface.co/google/gemma-4-12B-it), do Google. Uso sujeito aos termos do Gemma.
- Arquivos quantizados: [google](https://huggingface.co/google/gemma-4-12B-it-qat-q4_0-gguf) e [unsloth](https://huggingface.co/unsloth/gemma-4-12b-it-GGUF).
- Motor: [llama.cpp](https://github.com/ggml-org/llama.cpp) (MIT).
