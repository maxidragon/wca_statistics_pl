require_relative "../../core/grouped_statistic"

# Ranks the largest competition each Polish organizer/delegate ran alone,
# and each team (exact set of people) ran together.
class LargestCompetitionByRole < GroupedStatistic
  ROLES = {
    organizer: { table: "competition_organizers", column: "organizer_id", participle: "organized", noun: "organizers", category: :organizing },
    delegate: { table: "competition_delegates", column: "delegate_id", participle: "delegated", noun: "delegates", category: :delegating }
  }.freeze

  LIMIT = 50

  def initialize(role:)
    @role = ROLES.fetch(role)
    @title = "Largest competition #{@role[:participle]}"
    @category = @role[:category]
    @note = "Only competitions in Poland are included. Size is the number of competitors with at least one result. " \
      "Alone lists each Polish person's largest competition where they were the only one of the #{@role[:noun]}. " \
      "In a team lists the largest competition of each exact team of two or more #{@role[:noun]} with at least one Polish member; " \
      "a competition with an extra or a missing person counts for a different team. " \
      "Ties go to the earlier competition."
    @table_header = { "Competitors" => :right, "Person" => :left, "Competition" => :left }
  end

  def query
    <<-SQL
      WITH competitors_by_competition AS (
        SELECT competition_id, COUNT(DISTINCT person_id) competitors_count
        FROM results
        GROUP BY competition_id
      )
      SELECT
        competition.id competition_id,
        competition.start_date,
        competitors_by_competition.competitors_count,
        CONCAT('[', competition.cell_name, '](https://www.worldcubeassociation.org/competitions/', competition.id, ')') competition_link,
        user.id user_id,
        user.name user_name,
        user.country_iso2 = 'PL' polish,
        CASE
          WHEN user.wca_id IS NOT NULL THEN CONCAT('[', user.name, '](https://www.worldcubeassociation.org/persons/', user.wca_id, ')')
          ELSE user.name
        END person_link
      FROM #{@role[:table]} role
      JOIN competitions competition ON competition.id = role.competition_id
      JOIN competitors_by_competition ON competitors_by_competition.competition_id = competition.id
      JOIN users user ON user.id = role.#{@role[:column]}
      WHERE competition.country_id = 'Poland'
        AND competition.show_at_all = 1
        AND competition.cancelled_at IS NULL
        AND competition.start_date < CURDATE()
    SQL
  end

  def transform(query_results)
    competitions = query_results
      .group_by { |row| row["competition_id"] }
      .values
      .select { |people| people.any? { |person| person["polish"] == 1 } }
      .map do |people|
        people = people.sort_by { |person| person["user_name"] }
        people.first.merge(
          "team_key" => people.map { |person| person["user_id"] }.sort,
          "team_links" => people.map { |person| person["person_link"] }.join(" + ")
        )
      end
    alone, team = competitions.partition { |competition| competition["team_key"].size == 1 }
    [
      ["Alone", largest_per_team(alone), @table_header],
      ["In a team", largest_per_team(team), { "Competitors" => :right, "Team" => :left, "Competition" => :left }]
    ]
  end

  private

  def largest_per_team(rows)
    rows
      .group_by { |row| row["team_key"] }
      .map { |_, team_rows| team_rows.min_by { |row| [-row["competitors_count"], row["start_date"]] } }
      .sort_by { |row| [-row["competitors_count"], row["start_date"]] }
      .first(LIMIT)
      .map { |row| [row["competitors_count"], row["team_links"], row["competition_link"]] }
  end
end
