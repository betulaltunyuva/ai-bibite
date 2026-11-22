-- Günlük (diary) kayıtlarına detay alanları ekler. Tekrar çalıştırılabilir.
-- Uygulama bu alanları dolu bulursa "Yemek Detayı" ekranında gösterir;
-- yoksa eski (kısa) kayıt biçimine geri döner.

alter table public.diary add column if not exists protein double precision;
alter table public.diary add column if not exists carbs double precision;
alter table public.diary add column if not exists fat double precision;
alter table public.diary add column if not exists fiber double precision;
alter table public.diary add column if not exists sugar double precision;
alter table public.diary add column if not exists health_score int;
alter table public.diary add column if not exists portion text;
alter table public.diary add column if not exists ingredients jsonb;
alter table public.diary add column if not exists healthier_alternative text;
