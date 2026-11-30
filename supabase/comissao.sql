-- Comissão por venda da Formação 7D.
-- Rode este arquivo inteiro uma vez no SQL Editor do projeto open-sdr (depois do formacao-7d.sql).

-- Percentual de cada login. Começa em 2%; só a gestão altera (regra já existente de membros).
alter table public.membros
  add column comissao_pct numeric(5, 2) not null default 2 check (comissao_pct between 0 and 100);

-- Quem vendeu e o percentual valendo no momento da venda.
alter table public.alunos_7d
  add column vendido_por uuid references public.membros(user_id) on delete set null,
  add column comissao_pct numeric(5, 2) check (comissao_pct is null or comissao_pct between 0 and 100);

-- O percentual vem do cadastro da pessoa. Só a gestão ajusta à mão ou registra venda no nome de outra pessoa.
create function public.aluno_7d_comissao() returns trigger
language plpgsql security definer set search_path = '' as $$
declare gestao boolean := public.eh_gestao();
begin
  if new.vendido_por is null then
    new.comissao_pct := null;
    return new;
  end if;
  if not gestao and new.vendido_por <> auth.uid()
     and (tg_op = 'INSERT' or new.vendido_por is distinct from old.vendido_por) then
    raise exception 'Só a gestão registra venda no nome de outra pessoa';
  end if;
  if tg_op = 'UPDATE' and not gestao and new.vendido_por is not distinct from old.vendido_por
     and old.comissao_pct is not null then
    new.comissao_pct := old.comissao_pct;
  elsif not gestao or new.comissao_pct is null
     or (tg_op = 'UPDATE' and new.vendido_por is distinct from old.vendido_por and new.comissao_pct is not distinct from old.comissao_pct) then
    select m.comissao_pct into new.comissao_pct from public.membros m where m.user_id = new.vendido_por;
  end if;
  return new;
end $$;

revoke execute on function public.aluno_7d_comissao() from public, anon, authenticated;

create trigger aluno_7d_comissao before insert or update on public.alunos_7d
  for each row execute function public.aluno_7d_comissao();

-- Vendas já fechadas antes desta mudança ficam com quem cadastrou o aluno, a 2%.
update public.alunos_7d
   set vendido_por = criado_por, comissao_pct = 2
 where fechado_em is not null and vendido_por is null and criado_por is not null;
