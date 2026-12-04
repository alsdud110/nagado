-- 나가도 돼? — 수집 함수를 매시 45분에 자동 실행.
-- collect 함수를 배포한 "뒤에" SQL Editor 에서 실행한다.
-- 아래 <PROJECT_REF> 한 곳만 내 프로젝트 주소로 바꾼다(대시보드 Project Settings > General > Project ID).

select cron.unschedule(jobid) from cron.job where jobname = 'nagado-collect';

select cron.schedule('nagado-collect', '45 * * * *', $job$
  select net.http_post(
    url := 'https://<PROJECT_REF>.supabase.co/functions/v1/collect',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-collect-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'nagado_collect_secret')
    ),
    body := '{}'::jsonb,
    timeout_milliseconds := 140000
  );
$job$);

-- 지금 바로 한 번 실행(결과는 1~2분 뒤 아래 확인용 쿼리로 본다).
select net.http_post(
  url := 'https://<PROJECT_REF>.supabase.co/functions/v1/collect',
  headers := jsonb_build_object(
    'Content-Type', 'application/json',
    'x-collect-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'nagado_collect_secret')
  ),
  body := '{}'::jsonb,
  timeout_milliseconds := 140000
);

-- 확인용(따로 실행):
--   select ran_at, ok, summary from collect_runs order by ran_at desc limit 3;
--   select today_conditions('강동구');
