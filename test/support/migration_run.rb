# frozen_string_literal: true

# Running the journal's migrations on a database of the test's own, to a
# version or to the end: what the migration tests share.
module MigrationRun
    def connect(path) = Sequel.sqlite(path, foreign_keys: true)

    def migrate_db(db, target = nil)
        Sequel::Migrator.run(db, Ledger::Journal::MIGRATIONS,
                             table: Ledger::Journal::SCHEMA_TABLE, target:)
    end

    # The test's own database, @db.
    def migrate(target = nil) = migrate_db(@db, target)
end
