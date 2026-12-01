require_relative "../../core/statistic"

# Ranks Polish organizers/delegates by the average size of the
# competitions they organized/delegated.
class AverageCompetitionSizeByRole < Statistic
  ROLES = {
    organizer: { table: "competition_organizers", column: "organizer_id", participle: "organized", noun: "organizers", category: :organizing },
    delegate: { table: "competition_delegates", column: "delegate_id", participle: "delegated", noun: "delegates", category: :delegating }
  }.freeze

  MIN_COMPETITIONS = 3

  def initialize(role:)
    @role = ROLES.fetch(role)
    @title = "Average size of competitions #{@role[:participle]}"
    @category = @role[:category]
    @note = "Size is the number of competitors with at least one result. " \
      "Every competition counts for each of its #{@role[:noun]}, alone or in a team. " \
      "Competitions abroad are included. Only Polish #{@role[:noun]} with at least #{MIN_COMPETITIONS} competitions are listed."
    @table_header = { "Average competitors" => :right, "Person" => :left, "Competitions" => :right }
  end

  def query
    <<-SQL
      WITH competitors_by_competition AS (
        SELECT competition_id, COUNT(DISTINCT person_id) competitors_count
        FROM results
        GROUP BY competition_id
      )
      SELECT
        ROUND(AVG(competitors_by_competition.competitors_count), 2) average_size,
        CASE
          WHEN user.wca_id IS NOT NULL THEN CONCAT('[', user.name, '](https://www.worldcubeassociation.org/persons/', user.wca_id, ')')
          ELSE user.name
        END person_link,
        COUNT(*) competitions_count
      FROM #{@role[:table]} role
      JOIN competitions competition ON competition.id = role.competition_id
      JOIN competitors_by_competition ON competitors_by_competition.competition_id = competition.id
      JOIN users user ON user.id = role.#{@role[:column]} AND user.country_iso2 = 'PL'
      WHERE competition.show_at_all = 1
        AND competition.cancelled_at IS NULL
        AND competition.start_date < CURDATE()
      GROUP BY user.id
      HAVING competitions_count >= #{MIN_COMPETITIONS}
      ORDER BY average_size DESC, competitions_count DESC
    SQL
  end

  def transform(query_results)
    query_results.map do |result|
      [format("%.2f", result["average_size"]), result["person_link"], result["competitions_count"]]
    end
  end
end
