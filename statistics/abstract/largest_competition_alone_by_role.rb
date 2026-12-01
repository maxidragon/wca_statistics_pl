require_relative "../../core/statistic"

# Ranks each Polish organizer/delegate by the largest competition
# where they were the only organizer/delegate.
class LargestCompetitionAloneByRole < Statistic
  ROLES = {
    organizer: { table: "competition_organizers", column: "organizer_id", participle: "organized", noun: "organizer", category: :organizing },
    delegate: { table: "competition_delegates", column: "delegate_id", participle: "delegated", noun: "delegate", category: :delegating }
  }.freeze

  def initialize(role:)
    @role = ROLES.fetch(role)
    @title = "Largest competition #{@role[:participle]} alone"
    @category = @role[:category]
    @note = "Each person's largest competition where they were the only #{@role[:noun]}. " \
      "Size is the number of competitors with at least one result. Ties go to the earlier competition."
    @table_header = { "Competitors" => :right, "Person" => :left, "Competition" => :left }
  end

  def query
    <<-SQL
      WITH sole_role AS (
        SELECT competition_id, MIN(#{@role[:column]}) user_id
        FROM #{@role[:table]}
        GROUP BY competition_id
        HAVING COUNT(*) = 1
      ),
      competitors_by_competition AS (
        SELECT competition_id, COUNT(DISTINCT person_id) competitors_count
        FROM results
        GROUP BY competition_id
      ),
      ranked AS (
        SELECT
          sole_role.user_id,
          competition.id competition_id,
          competition.cell_name,
          competition.start_date,
          competitors_by_competition.competitors_count,
          ROW_NUMBER() OVER (
            PARTITION BY sole_role.user_id
            ORDER BY competitors_by_competition.competitors_count DESC, competition.start_date
          ) position
        FROM sole_role
        JOIN competitions competition ON competition.id = sole_role.competition_id
        JOIN competitors_by_competition ON competitors_by_competition.competition_id = competition.id
        WHERE competition.show_at_all = 1
          AND competition.cancelled_at IS NULL
          AND competition.start_date < CURDATE()
      )
      SELECT
        ranked.competitors_count,
        CASE
          WHEN user.wca_id IS NOT NULL THEN CONCAT('[', user.name, '](https://www.worldcubeassociation.org/persons/', user.wca_id, ')')
          ELSE user.name
        END person_link,
        CONCAT('[', ranked.cell_name, '](https://www.worldcubeassociation.org/competitions/', ranked.competition_id, ')') competition_link
      FROM ranked
      JOIN users user ON user.id = ranked.user_id AND user.country_iso2 = 'PL'
      WHERE ranked.position = 1
      ORDER BY ranked.competitors_count DESC, ranked.start_date
      LIMIT 50
    SQL
  end
end
