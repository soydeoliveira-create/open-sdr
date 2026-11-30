-- Formação TRIBUTARISTA 7D START: cadastro e funil de venda dos alunos.
-- Rode este arquivo inteiro uma vez no SQL Editor do projeto open-sdr (depois do supabase.sql).

create table public.alunos_7d (
  id                 uuid primary key default gen_random_uuid(),
  nome               text not null check (btrim(nome) <> ''),
  cpf                text,
  email              text,
  telefone           text,
  cidade             text,
  uf                 text,
  profissao          text,
  endereco           text,
  origem             text,
  turma              text,
  contato_id         uuid references public.contatos(id) on delete set null,
  vendedora_id       uuid references public.vendedoras(id) on delete set null,
  etapa              text not null default 'contato'
                     check (etapa in ('contato', 'engajamento', 'fechamento', 'nota', 'plataforma', 'matriculado', 'perdido')),
  proxima_acao       date,
  valor              numeric(10, 2) check (valor is null or valor >= 0),
  forma_pagamento    text,
  parcelas           integer check (parcelas is null or parcelas between 1 and 24),
  fechado_em         date,
  nf_numero          text,
  nf_emitida_em      date,
  acesso_email       text,
  acesso_liberado_em date,
  motivo_perda       text,
  observacoes        text,
  criado_por         uuid default auth.uid() references public.membros(user_id) on delete set null,
  criado_em          timestamptz not null default now(),
  atualizado_em      timestamptz not null default now(),
  constraint alunos_7d_tem_meio_de_contato
    check (nullif(btrim(telefone), '') is not null or nullif(btrim(email), '') is not null),
  constraint alunos_7d_fechamento_completo
    check (etapa not in ('nota', 'plataforma', 'matriculado')
           or (valor is not null and forma_pagamento is not null and fechado_em is not null)),
  constraint alunos_7d_nota_completa
    check (etapa not in ('plataforma', 'matriculado') or (nf_numero is not null and nf_emitida_em is not null)),
  constraint alunos_7d_acesso_completo
    check (etapa <> 'matriculado' or acesso_liberado_em is not null),
  constraint alunos_7d_perda_com_motivo
    check (etapa <> 'perdido' or motivo_perda is not null)
);

create index alunos_7d_etapa_idx on public.alunos_7d (etapa);
create index alunos_7d_contato_idx on public.alunos_7d (contato_id);

create table public.alunos_7d_historico (
  id         uuid primary key default gen_random_uuid(),
  aluno_id   uuid not null references public.alunos_7d(id) on delete cascade,
  tipo       text not null check (tipo in ('ligacao', 'whatsapp', 'email', 'nota', 'sistema')),
  texto      text not null check (btrim(texto) <> ''),
  criado_por uuid default auth.uid() references public.membros(user_id) on delete set null,
  criado_em  timestamptz not null default now()
);

create index alunos_7d_historico_idx on public.alunos_7d_historico (aluno_id, criado_em desc);

create function public.aluno_7d_carimbo() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.atualizado_em := now();
  return new;
end $$;

create trigger aluno_7d_carimbo before update on public.alunos_7d
  for each row execute function public.aluno_7d_carimbo();

-- Cada mudança de etapa entra no histórico do aluno.
create function public.aluno_7d_historico() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  nome_etapa constant jsonb := '{"contato":"Contato inicial","engajamento":"Engajamento","fechamento":"Fechamento","nota":"Compra efetivada","plataforma":"Cadastro na plataforma","matriculado":"Matriculado","perdido":"Perdido"}';
begin
  if tg_op = 'INSERT' then
    insert into public.alunos_7d_historico (aluno_id, tipo, texto, criado_por)
    values (new.id, 'sistema', 'Aluno cadastrado em ' || (nome_etapa ->> new.etapa), auth.uid());
  elsif new.etapa is distinct from old.etapa then
    insert into public.alunos_7d_historico (aluno_id, tipo, texto, criado_por)
    values (new.id, 'sistema',
            'Etapa: ' || (nome_etapa ->> new.etapa)
            || case when new.etapa = 'perdido' then ' (' || new.motivo_perda || ')' else '' end,
            auth.uid());
  end if;
  return null;
end $$;

create trigger aluno_7d_historico after insert or update on public.alunos_7d
  for each row execute function public.aluno_7d_historico();

alter table public.alunos_7d           enable row level security;
alter table public.alunos_7d_historico enable row level security;

revoke all on public.alunos_7d, public.alunos_7d_historico from anon, authenticated;
grant select, insert, update, delete on public.alunos_7d           to authenticated;
grant select, insert                 on public.alunos_7d_historico to authenticated;
revoke execute on function public.aluno_7d_historico() from public, anon, authenticated;

create policy alunos_7d_ler on public.alunos_7d for select to authenticated using (public.eh_membro());
create policy alunos_7d_criar on public.alunos_7d for insert to authenticated with check (public.eh_membro());
create policy alunos_7d_editar on public.alunos_7d for update to authenticated
  using (public.eh_membro()) with check (public.eh_membro());
create policy alunos_7d_excluir on public.alunos_7d for delete to authenticated using (public.eh_gestao());

create policy alunos_7d_historico_ler on public.alunos_7d_historico for select to authenticated using (public.eh_membro());
create policy alunos_7d_historico_criar on public.alunos_7d_historico for insert to authenticated
  with check (public.eh_membro() and tipo <> 'sistema' and criado_por = auth.uid());
