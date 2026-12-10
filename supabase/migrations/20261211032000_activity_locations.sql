-- Coordinates so events can be shown on a map and sorted by distance.
alter table public.activities
  add column if not exists latitude double precision check (latitude between -90 and 90),
  add column if not exists longitude double precision check (longitude between -180 and 180);

grant update (latitude, longitude) on public.activities to authenticated;

-- Demo events around Thrissur.
update public.activities set latitude = 10.5276, longitude = 76.2144 where location_name ilike 'Thekkinkadu Maidan%' and latitude is null;
update public.activities set latitude = 10.5325, longitude = 76.2036 where location_name ilike '%Punkunnam%' and latitude is null;
update public.activities set latitude = 10.5231, longitude = 76.1958 where location_name ilike '%Ayyanthole%' and latitude is null;
update public.activities set latitude = 10.5544, longitude = 76.1636 where location_name ilike 'Vilangan Kunnu%' and latitude is null;
