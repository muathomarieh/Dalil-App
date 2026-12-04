-- The app covers three places (Petra, Qusayr Amra, Qasr Kharana), so the visit achievements for the
-- other Jordan sites from 20261120002000_reference_data.sql can never be earned. They are removed;
-- `petra` and `desert-castles` stay. Deleting cascades to user_achievements and the XP trigger
-- debits any XP they awarded (none were earned on the live project when this ran).
-- Idempotent: safe to re-run.

begin;

delete from public.achievements
where slug in ('jerash', 'wadi-rum', 'aqaba', 'amman-citadel', 'mount-nebo', 'madaba',
               'dana-biosphere-reserve', 'ajloun-castle', 'umm-qais', 'kerak-castle');

commit;
