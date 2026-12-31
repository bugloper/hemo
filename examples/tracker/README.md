# tracker

A small project-management API built with hemo: accounts, projects with members, tasks, attachments, an email when you're given a task, and a digest of your open tasks on weekday mornings.

It started as `hemo new`, `hemo generate auth` and two scaffolds, and uses only what hemo's README documents. CI compiles and tests it with every change to hemo.

- **Who sees what:** `membership` and `ownership` in `app/models/member.blood`. A project you're not in is a 404, so nobody learns that it exists.
- **Changes that belong together,** such as a task and the job that mails about it: `add_task` in `app/controllers/projects.blood`.
- **Files:** `attach` and `download` in `app/controllers/tasks.blood`.

To run it, from this folder:

```sh
cp .env.example .env      # set DATABASE_URL
hemo db create && hemo db migrate && hemo server
```

There is no web interface, and owners can't hand a project over.
