-- 80 · Tenancy agreements: up to 10 photos, or one PDF, each kept exactly as it was taken
--      (safe to run again; no agreement, tenant or file is deleted or changed)
--
--  The landlord adds the pages of the signed agreement (photos from the phone or taken with the camera, up to 10),
--  checks them, then uploads them as photos (one file per page) or as one PDF made from them. Photos are no longer
--  made smaller before they are uploaded, so a file may now be up to 50 MB (a phone photo is usually 2–8 MB; a PDF of
--  10 of them can be 30–50 MB). Uploading again replaces the agreement there was (the app deletes the old files).
--  Who can open an agreement is unchanged (database/65): the landlord who uploaded it and the tenant it is for.
--  Note: Supabase's own upload limit for the project (Storage settings) must be 50 MB or more; 50 MB is its default.

update storage.buckets
set allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'application/pdf'],
    file_size_limit = 52428800 -- 50 MB
where id = 'agreements';
