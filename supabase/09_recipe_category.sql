-- 09. 레시피 카테고리 (UC-E01 보완)
-- 레시피 등록·수정 때 카테고리(반찬 · 밥 · 국·찌개 · 일품 · 면 · 간식·음료 · 기타)를 저장한다.
-- recipe.category 열은 01_schema.sql 에 이미 있어서, 등록·수정 함수만 바꾼다.

create or replace function public.create_recipe(payload jsonb)
returns bigint language plpgsql set search_path = public as $$
declare new_id bigint; uid uuid := auth.uid(); cat text := nullif(trim(payload->>'category'), '');
begin
  if uid is null then raise exception '로그인이 필요해요' using errcode = '28000'; end if;
  if coalesce(trim(payload->>'title'), '') = '' then raise exception '요리 이름을 입력해 주세요'; end if;
  if cat is not null and cat not in ('반찬', '밥', '국·찌개', '일품', '면', '간식·음료', '기타') then raise exception '카테고리를 다시 골라 주세요'; end if;
  if jsonb_array_length(coalesce(payload->'ingredients', '[]')) = 0 then raise exception '재료를 1개 이상 추가해 주세요'; end if;
  if jsonb_array_length(coalesce(payload->'steps', '[]')) = 0 then raise exception '조리 단계를 1개 이상 적어 주세요'; end if;

  insert into recipe (writer_id, title, intro, emoji, main_photo, cooking_time, difficulty, servings, category)
  values (uid, trim(payload->>'title'), nullif(payload->>'intro', ''), coalesce(payload->>'emoji', '🍽️'),
          nullif(payload->>'mainPhoto', ''), coalesce((payload->>'cookingTime')::int, 20),
          coalesce(payload->>'difficulty', '쉬움'), coalesce((payload->>'servings')::int, 2), cat)
  returning recipe_id into new_id;

  insert into recipe_ingredient (recipe_id, ingredient_id, quantity, unit)
  select new_id, (x->>'ingredientId')::bigint, nullif(x->>'quantity', '')::numeric, coalesce(x->>'unit', '개')
  from jsonb_array_elements(payload->'ingredients') x;

  insert into recipe_step (recipe_id, step_number, description, step_photo, timer_seconds)
  select new_id, n, x->>'description', nullif(x->>'stepPhoto', ''), nullif(x->>'timerSeconds', '')::int
  from jsonb_array_elements(payload->'steps') with ordinality as t(x, n);

  return new_id;
end $$;

create or replace function public.update_recipe(p_recipe_id bigint, payload jsonb)
returns void language plpgsql set search_path = public as $$
declare uid uuid := auth.uid(); cat text := nullif(trim(payload->>'category'), '');
begin
  if uid is null then raise exception '로그인이 필요해요' using errcode = '28000'; end if;
  if not exists (select 1 from recipe where recipe_id = p_recipe_id and writer_id = uid) then
    raise exception '내가 등록한 레시피만 수정할 수 있어요' using errcode = '42501';
  end if;
  if coalesce(trim(payload->>'title'), '') = '' then raise exception '요리 이름을 입력해 주세요'; end if;
  if cat is not null and cat not in ('반찬', '밥', '국·찌개', '일품', '면', '간식·음료', '기타') then raise exception '카테고리를 다시 골라 주세요'; end if;
  if jsonb_array_length(coalesce(payload->'ingredients', '[]')) = 0 then raise exception '재료를 1개 이상 추가해 주세요'; end if;
  if jsonb_array_length(coalesce(payload->'steps', '[]')) = 0 then raise exception '조리 단계를 1개 이상 적어 주세요'; end if;

  update recipe set title = trim(payload->>'title'), intro = nullif(payload->>'intro', ''),
    main_photo = nullif(payload->>'mainPhoto', ''), cooking_time = coalesce((payload->>'cookingTime')::int, cooking_time),
    difficulty = coalesce(payload->>'difficulty', difficulty), servings = coalesce((payload->>'servings')::int, servings),
    category = coalesce(cat, category)
  where recipe_id = p_recipe_id;

  delete from recipe_ingredient where recipe_id = p_recipe_id;
  insert into recipe_ingredient (recipe_id, ingredient_id, quantity, unit)
  select p_recipe_id, (x->>'ingredientId')::bigint, nullif(x->>'quantity', '')::numeric, coalesce(x->>'unit', '개')
  from jsonb_array_elements(payload->'ingredients') x;

  delete from recipe_step where recipe_id = p_recipe_id;
  insert into recipe_step (recipe_id, step_number, description, step_photo, timer_seconds)
  select p_recipe_id, n, x->>'description', nullif(x->>'stepPhoto', ''), nullif(x->>'timerSeconds', '')::int
  from jsonb_array_elements(payload->'steps') with ordinality as t(x, n);
end $$;
