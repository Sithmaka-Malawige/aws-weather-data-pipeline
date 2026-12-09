# Day notes

## Day 2 — S3, IAM and AWS CLI (Dec 9, 2026)
- Created an S3 data lake bucket in ap-south-1 with raw, processed and athena-results zones.
- Enabled versioning and tested it by uploading the same file twice (two version IDs).
- Added lifecycle rules: Athena results expire after 7 days, old versions are deleted after 7 days.
- Wrote a least-privilege IAM policy in JSON that gives read-only access to one bucket.
- Installed and configured AWS CLI, and used it to upload, list and download S3 files.
- Rotated a leaked access key: deactivated and deleted it, then created a new one.