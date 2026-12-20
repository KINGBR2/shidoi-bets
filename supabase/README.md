# Configuração do banco de dados — Shidoi Bets

O site ainda usa armazenamento local no navegador. Esta pasta prepara a migração para contas e pontos sincronizados usando Supabase.

## 1. Criar o projeto
1. Crie um projeto no Supabase usando o plano gratuito.
2. Abra **SQL Editor**.
3. Cole e execute todo o conteúdo de `schema.sql`.
4. Em **Authentication → Providers**, mantenha Email habilitado.
5. Em **Authentication → URL Configuration**, adicione o endereço público do Shidoi Bets como Site URL e Redirect URL.

## 2. Chaves para conectar o site
Em **Project Settings → API**, copie:
- Project URL
- Publishable key (ou anon public key, se esse for o nome exibido)

Essas duas informações públicas podem ser usadas no navegador. **Nunca** coloque a secret key ou service_role key no HTML, GitHub ou mensagens.

## 3. Criar os administradores
1. Registre Sid e Sete pelo fluxo normal de cadastro do site, depois de a autenticação ser conectada.
2. No Supabase, abra **Authentication → Users** e copie o UUID de cada conta.
3. No SQL Editor, execute um comando para cada UUID, substituindo o valor:

```sql
update public.profiles set role = 'admin' where id = 'UUID-DA-CONTA';
```

Não atribua o papel de administrador a contas de jogadores. Use senhas fortes e diferentes.

## Segurança incluída
- Cada jogador pode ler apenas seu perfil e seu histórico.
- Administradores podem consultar perfis e históricos.
- Alterações administrativas de pontos são feitas por função protegida e ficam registradas.
- O navegador não pode alterar diretamente o saldo.
- A função de recompensa permite somente adicionar pontos por minijogos, com limite por chamada.
- Não há função de aposta, débito por rodada ou perda de saldo.

## Estado atual
Este commit adiciona o esquema SQL e as instruções. A autenticação e a interface ainda precisam ser conectadas ao projeto Supabase depois que a URL e a chave pública forem configuradas.
