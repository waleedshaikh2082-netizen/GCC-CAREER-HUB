-- Requeue the five development alerts from the current release, not historical notifications.
insert into public.push_delivery_queue(notification_id,device_id)
select n.notification_id,d.device_id from public.notifications n cross join public.push_devices d
where n.dedupe_key like 'release:0.3.4:%'
on conflict do nothing;
-- The scheduler makes no network call while the outbox is empty.
select cron.schedule('careerhub-push-delivery','* * * * *',$$select careerhub_private.dispatch_pending_push();$$);
