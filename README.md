# Recomendação de Segurança

## 1. Objetivo

Análise de segurança do projeto Terraform e recomendações de segurança.

## 2. Resumo

Os riscos mais graves encontrados foram:

1. Banco RDS exposto à internet;
2. Bucket S3 configurado como público;
3. EC2 com `AdministratorAccess`;
4. Segredos hardcoded e escritos em `user_data`;
5. IMDSv2 não obrigatório;
6. SSH aberto para `0.0.0.0/0`;
7. Banco sem criptografia, sem proteção contra exclusão e sem snapshot final;
8. State do Terraform sem backend remoto seguro.

## 3. Vulnerabilidades, evidências e código corrigido

## 3.1 Banco de dados exposto à internet

**Severidade:** crítica

**Evidência no código**

Referência: `main.tf`, linhas 133-152

- `publicly_accessible = true`
- porta `5432` liberada para `0.0.0.0/0` no mesmo security group da aplicação
- `aws_db_subnet_group` usando subnet pública

**Risco**

O banco pode ser varrido externamente, sofrer brute force, exploração de falhas do engine, enumeração e tentativa de acesso direto. Além disso, o uso da subnet pública quebra a separação básica entre a camada de aplicação e a camada de dados.

**Correção recomendada**

- Mover o RDS para subnets privadas em pelo menos 2 AZs;
- Usar um security group exclusivo para o banco;
- Permitir `5432` apenas a partir do security group da aplicação;
- Tornar o banco privado;
- Ativar criptografia, backup e proteção contra exclusão.

## 3.2 Bucket S3 público

**Severidade:** crítica

**Evidência no código**

Referência: `main.tf`, linhas 89-105

- `acl = "public-read"`
- `block_public_acls = false`
- `block_public_policy = false`
- `ignore_public_acls = false`
- `restrict_public_buckets = false`

**Risco**

Qualquer artefato armazenado pode se tornar acessível publicamente. Em um cenário real, isso exporia binários, dependências internas, arquivos sensíveis, configurações, pacotes de deploy e até chaves acidentalmente carregadas.

**Correção recomendada**

- Remover ACL pública;
- Bloquear qualquer acesso público no bucket;
- Ativar criptografia e versionamento;
- Negar requests sem TLS.

## 3.3 EC2 com privilégio administrativo total

**Severidade:** crítica

**Evidência no código**

Referência: `main.tf`, linhas 123-126

- `policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"`

**Risco**

Se a instância for comprometida, o atacante herdará acesso amplo ao ambiente AWS. Isso facilita movimentação lateral, criação de usuários, leitura de segredos, destruição de recursos e exfiltração.

**Correção recomendada**

- Remover `AdministratorAccess`;
- Conceder apenas as permissões mínimas;
- Para acesso operacional, preferir SSM Session Manager;
- Se a aplicação precisar ler parâmetros, conceder somente `ssm:GetParameter` no path exato.

## 3.4 Segredos hardcoded no código e no bootstrap

**Severidade:** crítica

**Evidência no código**

Referências:

- `variables.tf`, linhas 16-19
- `main.tf`, linhas 168-171
- `terraform.tfvars.example`, linhas 1-4

Evidências:

- `default   = "appuser123"`
- `echo "DB_PASSWORD=${var.db_password}" >> /etc/environment`
- `echo "SECRET_KEY=super-secret-development-key" >> /etc/environment`

**Risco**

Segredos em Terraform entram em risco por vários canais: Git, `terraform.tfstate`, logs do pipeline, histórico de shell, console da AWS e acesso local ao host. O `sensitive = true` apenas reduz a exibição em alguns contextos; ele não impede a persistência do valor no state.

**Correção recomendada**

- Remover qualquer senha default;
- Não injetar segredos em `user_data`;
- Deixar o RDS gerenciar a senha master com `manage_master_user_password = true`;
- Fazer a aplicação ler segredos em runtime via Parameter Store ou Secrets Manager.

## 3.5 IMDSv2 não obrigatório

**Severidade:** crítica

**Evidência no código**

Referência: `main.tf`, linhas 163-166

- `http_tokens = "optional"`

**Risco**

Essa configuração deixa a instância mais exposta ao roubo de credenciais por SSRF e técnicas equivalentes, porque o metadata service aceita requisições sem token.

**Correção recomendada**

- Exigir IMDSv2;
- Limitar o hop count, quando fizer sentido.

## 3.6 SSH aberto para toda a internet e EC2 com IP público

**Severidade:** alta

**Evidência no código**

Referências:

- `main.tf`, linhas 49-55
- `main.tf`, linhas 155-160

Evidências:

- porta `22/tcp` para `0.0.0.0/0`
- `associate_public_ip_address = true`
- instância na subnet pública

**Risco**

O host vira alvo direto de brute force, enumeração e abuso operacional. Se houver uma falha na aplicação ou no sistema, o atacante chegará diretamente à máquina.

**Correção recomendada**

- Mover a EC2 para subnet privada;
- Remover IP público;
- Substituir SSH por SSM Session Manager;
- Se o acesso administrativo por rede for inevitável, restringi-lo a CIDRs controlados.

## 3.7 Banco sem criptografia, sem snapshot final e sem proteção contra exclusão

**Severidade:** alta

**Evidência no código**

Referência: `main.tf`, linhas 138-152

- `storage_encrypted = false`
- `skip_final_snapshot = true`
- `deletion_protection = false`

**Risco**

Você amplia o impacto de erro operacional, sabotagem ou incidente interno. Em um ambiente real, isso aumenta o risco de perda de dados, restauração incompleta e não conformidade.

**Correção recomendada**

- Criptografar o storage;
- Habilitar backups;
- Exigir snapshot final;
- Ativar proteção contra exclusão.

## 3.8 Security group único para app e banco, com egress irrestrito

**Severidade:** alta

**Evidência no código**

Referência: `main.tf`, linhas 44-86

- o mesmo SG protege aplicação, SSH e banco;
- há `egress` total para `0.0.0.0/0`.

**Risco**

Você perde segmentação de rede e facilita a exfiltração de dados. Em caso de comprometimento da EC2, a ausência de restrição de saída acelera conexões para C2, download de payload e envio de dados para fora do ambiente.

**Correção recomendada**

- Separar SGs por função;
- Liberar apenas os tráfegos necessários;
- Restringir a saída quando houver conhecimento do destino.

## 3.9 AMI fixa sem controle de origem

**Severidade:** média

**Evidência no código**

Referência: `main.tf`, linhas 155-156

- `ami = "ami-0fc5d935ebf8bc3bc"`

**Risco**

Uma AMI fixa pode ficar obsoleta, não ser a imagem correta em outra conta/região e comprometer a rastreabilidade do patching.

**Correção recomendada**

- Buscar AMI por `data source`;
- Restringir o owner a um publisher confiável;
- Padronizar a rotação de imagem.

## 3.10 State local do Terraform, variáveis sem validação e outputs expostos

**Severidade:** média

**Evidência no código**

Referências:

- `providers.tf`, linhas 1-14
- `variables.tf`, linhas 1-20
- `outputs.tf`, linhas 1-10

Evidências:

- Não existe backend remoto definido;
- Não há `validation` nas variáveis;
- Outputs publicam detalhes de infraestrutura sem marcação de sensibilidade.

**Risco**

O state local facilita o vazamento de segredos e reduz a trilha de auditoria. Variáveis sem validação deixam passar configurações fracas. Outputs desnecessários podem vazar detalhes operacionais em CI/CD e logs.

**Correção recomendada**

- Usar backend remoto com criptografia e locking;
- Validar as variáveis;
- Tornar outputs sensíveis quando apropriado;
- Evitar exibir detalhes de ambientes reais.

## 4. Recomendações complementares

## 4.1 `.gitignore`

Mesmo que o repositório atual não tenha esse arquivo, ele deveria existir para reduzir o risco de commit acidental de state e variáveis locais.

```gitignore
.terraform/
*.tfstate
*.tfstate.*
*.tfvars
crash.log
.terraform.lock.hcl
```

## 4.2 Observabilidade e detecção

Não há hoje evidência de:

- CloudTrail;
- VPC Flow Logs;
- GuardDuty;
- AWS Config.

Esses itens não são patches locais simples no arquivo atual, mas são controles importantes para detecção e resposta. A recomendação é incluí-los no baseline de segurança.

## 5. Conclusão

O código atual concentra vulnerabilidades de exposição, privilégio excessivo e tratamento inadequado de segredos. O caminho correto não é ajustar um ou dois parâmetros isolados, e sim endurecer a arquitetura como um todo.
