# Metodologia de Análise de Cobertura de Testes

## Research Question (RQ)

> **"Qual é a cobertura de testes das mudanças de código em PRs que incluem arquivos de teste?"**

A pergunta foca em entender se desenvolvedores que modificam código e incluem testes no PR estão realmente testando as linhas que modificaram.

---

## Comparação de Metodologias

### ❌ Metodologia Anterior (Project-Wide Coverage)

**Abordagem:**
1. Para cada PR, executar cobertura no commit BEFORE (antes do merge)
2. Executar cobertura no commit AFTER (após o merge)
3. Calcular delta de cobertura global do projeto
4. Comparar `before_line_coverage_percent` vs `after_line_coverage_percent`

**Problema:** Esta abordagem mede a **cobertura total do projeto**, não a cobertura das mudanças específicas do PR.

**Exemplo do problema:**
- Projeto tem 10.000 linhas, 5.000 cobertas = **50% cobertura**
- PR adiciona 100 linhas de código + 20 linhas de teste
- Se os testes cobrem 50 das 100 novas linhas:
  - Nova cobertura = 5.050 / 10.100 = **50.0%** (praticamente igual!)
- O delta seria ~0%, mas **50% das mudanças não estão cobertas**

**Colunas geradas (não úteis para RQ):**
```
before_line_coverage_percent, after_line_coverage_percent, line_coverage_delta
before_branch_coverage_percent, after_branch_coverage_percent, branch_coverage_delta
lines_covered_before, lines_covered_after, total_lines
branches_covered_before, branches_covered_after, total_branches
```

**Tempo de execução:** ~2x (roda coverage em BEFORE e AFTER)

---

### ✅ Metodologia Atual (Diff-Coverage)

**Abordagem:**
1. Obter lista de arquivos e linhas modificadas no PR (via GitHub API)
2. Executar cobertura apenas no commit AFTER (estado final)
3. Cruzar linhas executadas com linhas modificadas
4. Calcular % de linhas modificadas que são cobertas

**Vantagem:** Mede diretamente **"das linhas que o desenvolvedor modificou, quantas são cobertas pelos testes?"**

**Exemplo do benefício:**
- PR adiciona 100 linhas de código
- Testes cobrem 50 dessas 100 linhas
- **Diff-coverage = 50%** ← Responde diretamente a RQ!

**Colunas geradas (diretamente úteis para RQ):**
```
diff_coverage_percent    # % de linhas modificadas cobertas (MÉTRICA PRINCIPAL)
diff_changed_lines       # Total de linhas adicionadas/modificadas no PR
diff_covered_lines       # Quantas dessas linhas são cobertas
diff_python_files        # Arquivos Python modificados
diff_files_with_coverage # Arquivos que têm dados de cobertura
diff_uncovered_files     # Arquivos com 0% de cobertura
```

**Tempo de execução:** ~1x (roda coverage apenas no AFTER)

---

## Como Funciona Tecnicamente

### 1. Parsing do Diff (GitHub API)

A API do GitHub retorna patches em formato unified diff:

```diff
@@ -10,5 +12,7 @@ def calculate():
     result = 0
-    old_code()
+    new_code()      # Linha 13 - ADICIONADA
+    more_code()     # Linha 14 - ADICIONADA
     return result
```

O módulo `diff_coverage.py` extrai as linhas adicionadas (13, 14 no exemplo).

### 2. Execução de Cobertura

Executamos `coverage run -m pytest <test_file>` e geramos `coverage.json`:

```json
{
  "files": {
    "/path/to/module.py": {
      "executed_lines": [1, 2, 3, 13, 15, 16],
      "missing_lines": [14, 17, 18]
    }
  }
}
```

### 3. Cálculo de Diff-Coverage

Cruzamos as linhas adicionadas com as linhas executadas:

```
Linhas adicionadas no PR:    {13, 14}
Linhas executadas (covered): {1, 2, 3, 13, 15, 16}

Interseção (cobertas):       {13}
Não cobertas:                {14}

Diff-coverage = 1/2 = 50%
```

### 4. Agregação por PR

Para cada PR, somamos todas as linhas modificadas em todos os arquivos Python:

```
Arquivo A: 10 linhas modificadas, 8 cobertas
Arquivo B: 5 linhas modificadas, 2 cobertas
Arquivo C: 3 linhas modificadas, 0 cobertas (0% - vai para diff_uncovered_files)

Total: 18 linhas modificadas, 10 cobertas
Diff-coverage do PR = 10/18 = 55.6%
```

---

## Schema do CSV Final

| Coluna | Tipo | Descrição |
|--------|------|-----------|
| `pr_id` | int | ID único do PR no GitHub |
| `pr_number` | int | Número do PR (ex: #3078) |
| `repo_owner` | str | Dono do repositório |
| `repo_name` | str | Nome do repositório |
| `html_url` | str | URL do PR |
| `pr_state` | str | Estado: open, closed |
| `pr_merged` | bool | Se foi merged |
| `test_file_path` | str | Arquivo de teste analisado |
| `file_status` | str | created, modified |
| `before_commit_sha` | str | SHA do commit antes do PR |
| `after_commit_sha` | str | SHA do commit após o PR |
| **`diff_coverage_percent`** | float | **% de linhas modificadas cobertas** |
| **`diff_changed_lines`** | int | **Total de linhas modificadas no PR** |
| **`diff_covered_lines`** | int | **Linhas modificadas que são cobertas** |
| `diff_python_files` | int | Arquivos .py modificados |
| `diff_files_with_coverage` | int | Arquivos com dados de cobertura |
| `diff_uncovered_files` | str | Lista de arquivos com 0% cobertura |
| `python_version_detected` | str | Versão Python do projeto |
| `python_version_used` | str | Versão usada na análise |
| `test_framework_detected` | str | Framework detectado |
| `test_framework_used` | str | Framework usado |
| `execution_time_seconds` | float | Tempo de análise |
| `status` | str | success, test_failed, etc. |
| `warnings` | str | Avisos durante execução |
| `error_message` | str | Mensagem de erro (se houver) |
| `failure_diagnosis` | json | Diagnóstico detalhado de falhas |
| `timestamp` | datetime | Data/hora da análise |

---

## Exemplos de Resultados

### PR com boa cobertura de mudanças
```
pr_number: 3075
diff_coverage_percent: 58.33
diff_changed_lines: 48
diff_covered_lines: 28
diff_uncovered_files: ""
```
**Interpretação:** O desenvolvedor cobriu 58% das linhas que modificou.

### PR com cobertura parcial
```
pr_number: 3078
diff_coverage_percent: 26.32
diff_changed_lines: 19
diff_covered_lines: 5
diff_uncovered_files: "src/crewai/tools/base_tool.py"
```
**Interpretação:** Apenas 26% das mudanças estão cobertas. O arquivo `base_tool.py` tem 0% de cobertura das suas mudanças.

### PR sem cobertura das mudanças
```
pr_number: 62092
diff_coverage_percent: 0.0
diff_changed_lines: 7
diff_covered_lines: 0
diff_uncovered_files: "source_facebook_pages/components.py; unit_tests/test_streams.py"
```
**Interpretação:** Nenhuma das 7 linhas modificadas é coberta. Os testes existem mas não executam o código modificado.

---

## Análises Possíveis com os Dados

### 1. Distribuição de Diff-Coverage
```python
df['diff_coverage_percent'].describe()
# Responde: Qual a cobertura típica das mudanças em PRs?
```

### 2. PRs com Mudanças Não Testadas
```python
df[df['diff_coverage_percent'] == 0]['pr_number'].count()
# Responde: Quantos PRs têm 0% de cobertura nas mudanças?
```

### 3. Correlação Tamanho vs Cobertura
```python
df.plot.scatter(x='diff_changed_lines', y='diff_coverage_percent')
# Responde: PRs maiores têm menor cobertura?
```

### 4. Arquivos Frequentemente Não Cobertos
```python
df['diff_uncovered_files'].str.split('; ').explode().value_counts()
# Responde: Quais arquivos são frequentemente modificados sem cobertura?
```

---

## Resumo

| Aspecto | Metodologia Anterior | Metodologia Atual |
|---------|---------------------|-------------------|
| **Métrica** | Cobertura global do projeto | Cobertura das mudanças |
| **Responde RQ?** | ❌ Indiretamente | ✅ Diretamente |
| **Execuções** | 2 (BEFORE + AFTER) | 1 (apenas AFTER) |
| **Tempo** | ~2x | ~1x |
| **Colunas CSV** | ~45 | ~27 |
| **Interpretação** | "O projeto tem X% cobertura" | "As mudanças do PR têm X% cobertura" |

A metodologia de **diff-coverage** responde diretamente à RQ: 
> "Desenvolvedores que incluem testes em seus PRs estão realmente testando as linhas que modificaram?"
