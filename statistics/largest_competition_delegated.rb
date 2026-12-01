require_relative "abstract/largest_competition_by_role"

class LargestCompetitionDelegated < LargestCompetitionByRole
  def initialize
    super(role: :delegate)
  end
end
