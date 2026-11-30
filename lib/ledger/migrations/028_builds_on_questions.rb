# frozen_string_literal: true

# A piece builds several questions (docs/journal.md, section 1): the
# link moves from `pieces.builds_id` to `questions.built_by_id`, the
# piece that builds a question, so a piece is named by as many
# questions as it builds and a question still has one builder at most.
# SQLite drops a column that a foreign key names only by rebuilding the
# table, so `pieces` is rebuilt from its own stored definition less the
# column and its foreign key, its other indexes made again, outside a
# migration transaction so that the foreign keys can be turned off
# around the rebuild. The events written before keep their rows: the
# key goes from the pieces' JSON and a null `built_by_id` joins the
# questions', so `undo` still finds the rows as they were left.

column = "`builds_id` INTEGER DEFAULT (NULL) NULL, "
foreign = ", FOREIGN KEY (`builds_id`) REFERENCES `questions` " \
          "ON DELETE NO ACTION ON UPDATE NO ACTION"
# The pieces' definition less the column and its foreign key, and its
# other indexes: [table SQL, [index SQL]].
definition = lambda do |db|
    sql = db.fetch("SELECT sql FROM sqlite_master WHERE name = 'pieces' " \
                   "AND type = 'table'").get(:sql)
    raise "pieces: builds_id not in its definition" unless
        sql.include?(column) && sql.include?(foreign)
    indexes = db.fetch("SELECT sql FROM sqlite_master WHERE type = 'index' " \
                       "AND tbl_name = 'pieces' AND sql IS NOT NULL AND " \
                       "name <> 'pieces_builds_id_index'").select_map(:sql)
    [sql.sub(column, "").sub(foreign, "").sub("`pieces`", "`pieces_new`"),
     indexes]
end

Sequel.migration do
    no_transaction

    up do
        alter_table(:questions) { add_foreign_key :built_by_id, :pieces }
        from(:questions).update(
            built_by_id: from(:pieces).where(builds_id: Sequel[:questions][:id])
                                      .select(:id)
        )
        synchronize do
            run("PRAGMA foreign_keys = OFF")
            begin
                kept, indexes = definition.call(self)
                names = from(:pieces).columns - [:builds_id]
                list = names.map { literal(it) }.join(", ")
                counter = from(:sqlite_sequence).where(name: "pieces")
                sequence = counter.get(:seq)
                transaction do
                    run(kept)
                    run("INSERT INTO pieces_new (#{list}) " \
                        "SELECT #{list} FROM pieces")
                    run("DROP TABLE pieces")
                    run("ALTER TABLE pieces_new RENAME TO pieces")
                    counter.update(seq: sequence) if sequence
                    indexes.each { run(it) }
                end
                problems = fetch("PRAGMA foreign_key_check").all
                raise "foreign keys broken by the rebuild: #{problems}" if
                    problems.any?
            ensure
                run("PRAGMA foreign_keys = ON")
            end
        end
        %i[before after].each do |side|
            event = from(:event_rows).exclude(side => nil)
            event.where(tbl: "pieces").update(
                side => Sequel.function(:json_remove, side, "$.builds_id")
            )
            event.where(tbl: "questions").update(
                side => Sequel.function(:json_insert, side, "$.built_by_id",
                                        nil)
            )
        end
    end
end
