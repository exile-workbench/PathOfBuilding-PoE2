describe("Squire", function()
	before_each(function()
		newBuild()
		build.characterLevelAutoMode = false
		build.characterLevel = 51
	end)

	local function newItem(base, lines)
		local item = new("Item"):Item("Rarity: RARE\nTest\n" .. base .. "\n" .. (lines or ""))
		build.itemsTab:AddItem(item, true)
		return item
	end

	local function refresh(config)
		for var, value in pairs(config or { }) do
			build.configTab.input[var] = value
		end
		build.configTab:BuildModList()
		build.buildFlag = true
		runCallback("OnFrame")
		return build.calcsTab.mainEnv
	end

	-- A Squire with the given items ({ [slot] = item }) in an item set of his own, using the given socketed gems
	local function summonSquire(items, gems, config)
		local gear = build.itemsTab:NewItemSet(2, "Squire")
		for slotName, item in pairs(items) do
			gear[slotName].selItemId = item.id
		end
		build.skillsTab:PasteSocketGroup("skillId:SquireCompanionPlayer Summon Squire 12/0  1\n" .. (gems or "Ice Strike 12/0  1"))
		build.skillsTab.socketGroupList[1].gemList[1].skillMinionItemSet = gear.id
		return refresh(config)
	end

	it("caps his damage reduction at the monster maximum, not the player's", function()
		local env = summonSquire({ ["Body Armour"] = newItem("Quilted Vest", "+100000 to Armour") })
		assert.are.equals(75, env.minion.output.PhysicalDamageReductionMax)
		assert.are.equals(75, env.minion.output.PhysicalDamageReduction)
		assert.are.equals(90, env.player.output.PhysicalDamageReductionMax)
	end)
end)
