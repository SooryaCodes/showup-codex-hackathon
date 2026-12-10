-- Let signed-in users save onboarding goals and daily journey fields (row access still limited by RLS to own rows)
grant update (goal, split, days_per_week, protein_target_g, start_weight_kg, target_weight_kg, onboarded_at) on public.profiles to authenticated;
grant update (photo_path, weight_kg, caption) on public.check_ins to authenticated;
