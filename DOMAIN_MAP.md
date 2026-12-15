# Domain Map

## Contexts

- [Content](./GLOSSARY.md): the knowledge the repository teaches: Book, Studies, End-to-end demos, Flavors
- [Tooling](./skills/GLOSSARY.md): how the repository is produced and maintained: Skills, Tools, Skeletons, Assistants

## Relationships

- **Tooling → Content**: a Tool generates and checks Studies and End-to-end demos through a Skeleton, and a Skill tells an agent when to run the Tool
- **Content → Tooling**: Flavor and Variant names are defined once in Content; Tools read them and never redefine them
