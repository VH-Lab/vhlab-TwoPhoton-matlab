function [cells, tpstack] = tpStackCellInfo(tpstack_file, exppath)
% TPSTACKCELLINFO - Describe each cell of an analyzetpstack stack in every recording
%
% [CELLS, TPSTACK] = TPSTACKCELLINFO(TPSTACK_FILE, [EXPPATH])
%
% Reads the analyzetpstack file TPSTACK_FILE (for example,
% '/data/2006-11-30/analysis/scratch/site1.stack') and returns a structure array
% CELLS with one entry per entry of the stack's cell list:
%
%   name       : The name of the cell, 'cell INDEX ref DIRNAME'. This is the name
%              :    used in 'listofcellnames' of the saved response and raw files.
%   index      : The index number of the cell
%   dirname    : The test directory where the cell was first drawn
%   type       : The type of the cell (a string, such as 'cell')
%   labels     : The labels of the cell (a cell array of strings)
%   recordings : A structure array with one entry for each test directory of the
%              :    stack in which the cell could have been recorded (the
%              :    directory where it was drawn and all later directories at
%              :    the same reference location), with fields
%              :      dirname   - the test directory
%              :      present   - 0/1 is the cell present in this recording?
%              :      xi, yi    - the outline of the cell in this recording
%              :      pixelinds - the pixel indexes of the cell in this recording
%              :      x, y      - the center of the outline (mean of xi and yi)
%
% The outline and presence of a cell in a recording take into account any
% changes that the user made in analyzetpstack (moving the cell, or marking it
% as not present); see ANALYZETPSTACK_GETCHANGES.
%
% EXPPATH is the experiment directory. If it is not given, it is assumed to be
% two directories above the directory that holds TPSTACK_FILE (that is,
% EXPPATH/analysis/scratch/TPSTACK_FILE).
%
% TPSTACK is the structure loaded from TPSTACK_FILE.
%
% See also: ANALYZETPSTACK, ANALYZETPSTACK_GETCHANGES, ANALYZETPSTACK_GETALLPARENTS

if nargin<2 || isempty(exppath),
	exppath = fileparts(fileparts(fileparts(tpstack_file)));
end;

tpstack = load(tpstack_file,'-mat');

ds = dirstruct(exppath);

 % a stand-in for the userdata of the analyzetpstack window
ud.ds = ds;
ud.slicelist = tpstack.slicelist;
ud.celllist = tpstack.celllist;
ud.celldrawinfo = struct('changes',[]);
if isfield(tpstack,'changes'),
	ud.celldrawinfo.changes = tpstack.changes;
else,
	ud.celldrawinfo = rmfield(ud.celldrawinfo,'changes');
end;

emptyrec = struct('dirname',{},'present',{},'xi',{},'yi',{},'pixelinds',{},'x',{},'y',{});

cells = struct('name',{},'index',{},'dirname',{},'type',{},'labels',{},'recordings',{});

for i=1:numel(tpstack.celllist),
	c = tpstack.celllist(i);
	cells(i).name = ['cell ' int2str(c.index) ' ref ' c.dirname];
	cells(i).index = c.index;
	cells(i).dirname = c.dirname;
	cells(i).type = c.type;
	labels = c.labels;
	if isempty(labels), labels = {}; elseif ischar(labels), labels = {labels}; end;
	cells(i).labels = labels;
	cells(i).recordings = emptyrec;
end;

for s=1:numel(tpstack.slicelist),
	dirname = tpstack.slicelist(s).dirname;
	ancestors = analyzetpstack_getallparents(ud,dirname);
	for i=1:numel(tpstack.celllist),
		if ~any(strcmp(tpstack.celllist(i).dirname,ancestors)), continue; end;
		changes = analyzetpstack_getChanges(ud,i,dirname,ancestors);
		rec.dirname = dirname;
		rec.present = double(changes.present);
		rec.xi = changes.xi;
		rec.yi = changes.yi;
		rec.pixelinds = changes.pixelinds;
		rec.x = mean(changes.xi(:));
		rec.y = mean(changes.yi(:));
		cells(i).recordings(end+1) = rec;
	end;
end;
